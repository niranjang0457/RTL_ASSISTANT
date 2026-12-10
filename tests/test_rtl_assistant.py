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
)
from rtl_agent import (
    _parse_rtl_and_tb,
    lint_rtl,
    save_outputs,
    simulate_rtl,
    syntax_check,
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

    def test_lint_rtl_flags_systemverilog(self) -> None:
        sv_code = "module bad(input logic clk); always_ff @(posedge clk) begin end endmodule"
        findings = lint_rtl(sv_code)
        self.assertTrue(any("logic" in f for f in findings))
        self.assertTrue(any("always_ff" in f for f in findings))
        self.assertTrue(any("i_rst_n" in f for f in findings))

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
        self.assertGreaterEqual(len(v_files), 12)
        for v_file in v_files:
            with self.subTest(module=v_file.name):
                res = syntax_check(v_file.read_text(encoding="utf-8"), "")
                self.assertEqual(res["status"], "passed", msg=res["output"])

    def test_all_sample_testbenches_simulate_pass(self) -> None:
        tb_dir = config.REPO_DIR / "tb"
        tb_files = sorted(tb_dir.glob("*_tb.v"))
        self.assertGreaterEqual(len(tb_files), 8)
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


if __name__ == "__main__":
    unittest.main()
