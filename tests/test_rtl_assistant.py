"""Unit and RTL simulation tests for RTL-Assistant."""

from pathlib import Path
import shutil
import sys
import tempfile
import unittest

ROOT_DIR = Path(__file__).resolve().parent.parent
if str(ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(ROOT_DIR))

import config
from indexer import (
    _extract_description,
    _extract_parameters,
    _extract_ports,
    _extract_submodules,
    _is_testbench_path,
    _split_with_overlap,
    _strip_comments,
    scan_repo,
)
from rtl_agent import (
    _expand_submodule_dependencies,
    _lexical_retrieve,
    _parse_rtl_and_tb,
    build_markdown_report,
    extract_rtl_summary,
    generate_port_instantiation,
    lint_rtl,
    parse_vcd_waves,
    save_outputs,
    simulate_rtl,
    syntax_check,
    verilator_lint,
    yosys_synth_check,
)


class IndexerParsingTests(unittest.TestCase):
    def test_strip_comments_and_extract_ports_params(self) -> None:
        sample = """
        // Description: Demo counter block
        /* input wire fake_port, */
        module demo_cnt #(
            parameter WIDTH = 8,
            parameter integer MAX_VAL = 255
        ) (
            input  wire             i_clk,
            input  wire             i_rst_n, // active-low reset
            output reg  [WIDTH-1:0] o_count
        );
            sub_mod #(.W(WIDTH)) u_sub (.i_clk(i_clk));
        endmodule
        """
        cleaned = _strip_comments(sample)
        self.assertNotIn("fake_port", cleaned)
        self.assertEqual(_extract_description(sample), "Demo counter block")
        self.assertEqual(_extract_ports(sample), ["i_clk", "i_rst_n", "o_count"])
        self.assertEqual(_extract_parameters(sample), ["WIDTH", "MAX_VAL"])
        self.assertEqual(_extract_submodules(sample, "demo_cnt"), ["sub_mod"])

    def test_is_testbench_path(self) -> None:
        repo = Path("/tmp/repo")
        self.assertTrue(_is_testbench_path(repo / "tb" / "uart_tx_tb.v", repo))
        self.assertTrue(_is_testbench_path(repo / "uart_tx_tb.v", repo))
        self.assertTrue(_is_testbench_path(repo / "tb_fifo.v", repo))
        self.assertFalse(_is_testbench_path(repo / "uart_tx.v", repo))

    def test_split_with_overlap(self) -> None:
        text = "A" * 100
        chunks = _split_with_overlap(text, max_chars=40, overlap=10)
        self.assertEqual(len(chunks), 3)
        self.assertEqual(len(chunks[0]), 40)


class AgentHelpersTests(unittest.TestCase):
    def test_parse_delimiters_and_fallback(self) -> None:
        delimited = "===RTL_START===\nmodule a; endmodule\n===RTL_END===\n===TB_START===\nmodule tb; endmodule\n===TB_END==="
        rtl, tb, warns = _parse_rtl_and_tb(delimited)
        self.assertIn("module a", rtl)
        self.assertIn("module tb", tb)
        self.assertEqual(warns, [])

        fenced = "```verilog\nmodule b; endmodule\n```\n```verilog\nmodule b_tb; endmodule\n```"
        rtl2, tb2, warns2 = _parse_rtl_and_tb(fenced)
        self.assertIn("module b", rtl2)
        self.assertIn("module b_tb", tb2)
        self.assertTrue(len(warns2) >= 1)

    def test_lint_rtl_flags_systemverilog_and_blocking_rules(self) -> None:
        sv_code = "module bad(input logic clk); always_ff @(posedge clk) begin end endmodule"
        findings = lint_rtl(sv_code)
        self.assertTrue(any("logic" in f for f in findings))
        self.assertTrue(any("always_ff" in f for f in findings))
        self.assertTrue(any("i_rst_n" in f for f in findings))

        bad_seq_comb = """
        module mix(input wire i_clk, input wire i_rst_n, input wire a, output reg q, output reg c);
            always @(posedge i_clk or negedge i_rst_n) begin
                if (!i_rst_n) q = 1'b0;
                else q = a;
            end
            always @(*) begin
                c <= a;
            end
        endmodule
        """
        mix_findings = lint_rtl(bad_seq_comb)
        self.assertTrue(any("Blocking assignment" in f for f in mix_findings))
        self.assertTrue(any("Non-blocking assignment" in f for f in mix_findings))

    def test_extract_rtl_summary_and_lexical_retrieve(self) -> None:
        rtl = """
        module top_demo #(parameter W = 8) (input wire i_clk, input wire i_rst_n, output wire [W-1:0] o_q);
            pwm_gen u_pwm (.i_clk(i_clk));
        endmodule
        """
        summary = extract_rtl_summary(rtl)
        self.assertEqual(summary["top_module"], "top_demo")
        self.assertEqual(summary["parameters"], ["W"])
        self.assertEqual(summary["ports"], ["i_clk", "i_rst_n", "o_q"])
        self.assertEqual(summary["submodules"], ["pwm_gen"])

        hits = _lexical_retrieve("Design a pwm_gen and watchdog_timer controller", top_k=4)
        mod_names = [h["module"] for h in hits]
        self.assertIn("pwm_gen", mod_names)
        self.assertIn("watchdog_timer", mod_names)

    def test_scan_repo_discovers_all_modules(self) -> None:
        mods = scan_repo()
        self.assertGreaterEqual(len(mods), 40)
        self.assertTrue(all(m["tb_file"] for m in mods))

    def test_generate_port_instantiation(self) -> None:
        snippet = generate_port_instantiation("dual_port_ram")
        self.assertIn("dual_port_ram #(", snippet)
        self.assertIn(".DATA_WIDTH(DATA_WIDTH)", snippet)
        self.assertIn(") u_dual_port_ram (", snippet)
        self.assertIn(".i_clk(i_clk)", snippet)
        self.assertIn(".o_rdata_b(o_rdata_b)", snippet)

    def test_lint_rtl_flags_nonsynthesizable_constructs(self) -> None:
        bad_rtl = """
        module non_synth(input wire i_clk, input wire i_rst_n, output reg o_q);
            initial o_q = 1'b0;
            always @(posedge i_clk or negedge i_rst_n) begin
                if (!i_rst_n) o_q <= 1'b0;
                else begin
                    #5 o_q <= 1'b1;
                    $display("tick");
                end
            end
        """
        findings = lint_rtl(bad_rtl)
        self.assertTrue(any("Unbalanced" in f for f in findings))
        self.assertTrue(any("`initial`" in f for f in findings))
        self.assertTrue(any("Time-delay" in f for f in findings))
        self.assertTrue(any("Simulation system task" in f for f in findings))

    def test_expand_submodule_dependencies_and_markdown_report(self) -> None:
        selected = [{"module": "axi_stream_fifo", "file": "axi_stream_fifo.v", "submodules": "fifo_sync", "score": 1.0}]
        catalog = {
            "fifo_sync": {"module": "fifo_sync", "file": "fifo_sync.v", "submodules": "", "score": 0.5}
        }
        expanded = _expand_submodule_dependencies(selected, catalog, limit=4)
        self.assertEqual([m["module"] for m in expanded], ["axi_stream_fifo", "fifo_sync"])

        md = build_markdown_report("demo", {
            "rtl": "module m; endmodule\n",
            "testbench": "module m_tb; endmodule\n",
            "syntax_report": {"status": "passed", "message": "ok"},
            "verilator_report": {"status": "passed", "message": "clean"},
            "yosys_report": {"status": "passed", "message": "ok"},
        })
        self.assertIn("Verilator Lint", md)
        self.assertIn("Yosys Synthesis Check", md)

    def test_save_outputs(self) -> None:
        result = {
            "rtl": "module m; endmodule\n",
            "testbench": "module m_tb; endmodule\n",
            "syntax_report": {"status": "passed", "message": "ok"},
            "sim_report": {"status": "passed", "message": "ok"},
            "lint_findings": [],
            "retrieved": [],
        }
        with tempfile.TemporaryDirectory() as tmpdir:
            paths = save_outputs("unit_test", result, output_dir=Path(tmpdir))
            self.assertTrue(paths["rtl"].exists())
            self.assertTrue(paths["tb"].exists())
            self.assertTrue(paths["report"].exists())


@unittest.skipUnless(shutil.which("iverilog") and shutil.which("vvp"), "iverilog/vvp not installed")
class SampleRepoRtlTests(unittest.TestCase):
    def test_all_sample_modules_compile_cleanly(self) -> None:
        v_files = sorted(config.REPO_DIR.glob("*.v"))
        self.assertGreaterEqual(len(v_files), 40)
        for v_file in v_files:
            with self.subTest(module=v_file.name):
                res = syntax_check(v_file.read_text(encoding="utf-8"), "")
                self.assertEqual(res["status"], "passed", msg=res["output"])

    def test_all_sample_testbenches_simulate_pass(self) -> None:
        tb_dir = config.REPO_DIR / "tb"
        tb_files = sorted(tb_dir.glob("*_tb.v"))
        self.assertGreaterEqual(len(tb_files), 40)
        for tb_file in tb_files:
            mod_name = tb_file.stem.removesuffix("_tb") + ".v"
            rtl_file = config.REPO_DIR / mod_name
            with self.subTest(tb=tb_file.name):
                self.assertTrue(rtl_file.exists(), f"Missing RTL for {tb_file.name}")
                res = simulate_rtl(
                    rtl_file.read_text(encoding="utf-8"),
                    tb_file.read_text(encoding="utf-8"),
                )
                self.assertEqual(res["status"], "passed", msg=res["output"])
                self.assertIn("PASS:", res["output"])

    def test_simulate_rtl_captures_vcd_summary(self) -> None:
        rtl = (config.REPO_DIR / "edge_detector.v").read_text(encoding="utf-8")
        tb = (config.REPO_DIR / "tb" / "edge_detector_tb.v").read_text(encoding="utf-8")
        res = simulate_rtl(rtl, tb, dump_vcd=True)
        self.assertEqual(res["status"], "passed", msg=res["output"])
        self.assertIn("$dumpvars", res["vcd_data"] if "$dumpvars" in res["vcd_data"] else "$var")
        self.assertGreater(res["vcd_summary"].get("signal_count", 0), 0)
        waves = parse_vcd_waves(res["vcd_data"])
        self.assertGreater(waves["max_time"], 0)
        self.assertGreater(len(waves["signals"]), 0)

    @unittest.skipUnless(shutil.which("verilator"), "verilator not installed")
    def test_verilator_lint_on_all_sample_modules(self) -> None:
        v_files = sorted(config.REPO_DIR.glob("*.v"))
        self.assertGreaterEqual(len(v_files), 40)
        for v_file in v_files:
            with self.subTest(module=v_file.name):
                res = verilator_lint(v_file.read_text(encoding="utf-8"))
                self.assertEqual(res["status"], "passed", msg=res["output"])

    @unittest.skipUnless(shutil.which("yosys"), "yosys not installed")
    def test_yosys_synth_check_on_sample_module(self) -> None:
        rtl = (config.REPO_DIR / "pwm_gen.v").read_text(encoding="utf-8")
        res = yosys_synth_check(rtl)
        self.assertEqual(res["status"], "passed", msg=res["output"])
        self.assertGreater(res["stats"].get("cells", 0), 0)
        self.assertIsInstance(res["stats"].get("cell_breakdown"), dict)

    def test_bel_compliance_and_port_details(self) -> None:
        from rtl_agent import compute_bel_compliance, extract_port_details, get_tool_versions

        rtl = (config.REPO_DIR / "edge_detector.v").read_text(encoding="utf-8")
        details = extract_port_details(rtl)
        self.assertTrue(any(d["name"] == "i_clk" and d["dir"] == "input" for d in details))
        self.assertTrue(any(d["dir"] == "output" for d in details))

        comp = compute_bel_compliance(
            rtl,
            syn={"status": "passed"},
            ver={"status": "passed"},
            yosys={"status": "passed"},
            sim={"status": "passed"},
            lint_notes=[],
        )
        self.assertEqual(comp["score"], 100)
        self.assertEqual(comp["grade"], "A+")

        versions = get_tool_versions()
        self.assertIn("iverilog", versions)

    def test_web_ui_verify_custom_endpoint(self) -> None:
        from starlette.testclient import TestClient
        import web_ui

        rtl = (config.REPO_DIR / "edge_detector.v").read_text(encoding="utf-8")
        tb = (config.REPO_DIR / "tb" / "edge_detector_tb.v").read_text(encoding="utf-8")
        client = TestClient(web_ui.app)

        r_status = client.get("/api/status")
        self.assertEqual(r_status.status_code, 200)
        self.assertIn("tool_versions", r_status.json())

        r_ver = client.post("/api/verify-custom", json={"rtl": rtl, "tb": tb, "run_sim": True})
        self.assertEqual(r_ver.status_code, 200)
        payload = r_ver.json()["rag"]
        self.assertEqual(payload["syntax_report"]["status"], "passed")
        self.assertEqual(payload["sim_report"]["status"], "passed")
        self.assertEqual(payload["compliance"]["score"], 100)
        self.assertGreater(payload["waves"]["max_time"], 0)


if __name__ == "__main__":
    unittest.main()
