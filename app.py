"""Streamlit UI for the local synthetic RTL-Assistant RAG demo."""

from pathlib import Path
import re

import streamlit as st
from pypdf import PdfReader

from config import EMBED_MODEL, LLM_MODEL, OLLAMA_HOST, REPO_DIR, SPECS_DIR, TEMPERATURE, TOP_K
from indexer import build_index, scan_repo
from rtl_agent import (
    build_markdown_report,
    check_environment,
    generate_port_instantiation,
    generate_rtl,
    get_catalog,
    retrieve,
    save_outputs,
    simulate_rtl,
    syntax_check,
    verilator_lint,
    yosys_synth_check,
)


def _read_uploaded_spec(uploaded_file) -> str:
    """Read text from a .txt or text-based .pdf upload."""
    name = uploaded_file.name.lower()
    if name.endswith(".txt"):
        return uploaded_file.read().decode("utf-8", errors="replace")
    if name.endswith(".pdf"):
        reader = PdfReader(uploaded_file)
        pages = [page.extract_text() or "" for page in reader.pages]
        text = "\n".join(pages).strip()
        if not text:
            raise ValueError(
                "No extractable text found in PDF. Image-only scanned PDFs are not supported; "
                "please upload a text-based PDF or .txt file."
            )
        return text
    raise ValueError("Unsupported file type. Please upload a .txt or .pdf file.")


def _list_sample_specs() -> list[Path]:
    """Return sorted sample specification files in `specs/`."""
    if not SPECS_DIR.is_dir():
        return []
    return sorted(p for p in SPECS_DIR.glob("*.txt") if p.is_file())


def _count_reused_modules(result: dict) -> list[str]:
    """Return retrieved module names referenced in the generated RTL."""
    rtl_code = result.get("rtl", "")
    return [
        item["module"]
        for item in result.get("retrieved", [])
        if re.search(rf"\b{re.escape(item['module'])}\b", rtl_code)
    ]


def _render_status_card(title: str, report: dict) -> None:
    """Render a compact status card for syntax, simulation, Verilator, or Yosys."""
    st.subheader(title)
    status = report.get("status", "skipped")
    msg = report.get("message", "")
    if status == "passed":
        st.success(msg or "Passed")
    elif status == "skipped":
        st.info(msg or "Skipped")
    else:
        st.error(msg or "Failed")
    if report.get("output"):
        st.code(report["output"], language="text")


def _render_result_tab(tab_label: str, result: dict, show_rag_details: bool) -> None:
    """Render generation outputs, EDA verification reports, and export buttons."""
    st.warning(
        "Draft RTL only: generated code must be reviewed, simulated, and verified by an RTL engineer before use."
    )

    for warn in result.get("warnings", []):
        st.caption(f"Warning: {warn}")

    rtl_code = result.get("rtl", "")
    tb_code = result.get("testbench", "")
    syntax_rep = result.get("syntax_report", {})
    sim_rep = result.get("sim_report", {})
    verilator_rep = result.get("verilator_report", {"status": "skipped", "message": "Not run."})
    yosys_rep = result.get("yosys_report", {"status": "skipped", "message": "Not run."})
    lint_findings = result.get("lint_findings", [])
    summary = result.get("rtl_summary", {})

    if summary and summary.get("top_module"):
        s1, s2, s3, s4 = st.columns(4)
        s1.metric("Top Module", summary["top_module"])
        s2.metric("Ports", len(summary.get("ports", [])))
        s3.metric("Submodules", len(summary.get("submodules", [])))
        s4.metric("RTL Lines", summary.get("lines", 0))

    if show_rag_details:
        retrieved = result.get("retrieved", [])
        st.subheader("Retrieved Repository Context")
        if not retrieved:
            st.info("No matching repository modules were retrieved for this specification.")
        else:
            used_names = _count_reused_modules(result)
            st.write(
                "**Retrieved module names referenced in generated RTL:** "
                + (", ".join(f"`{m}`" for m in used_names) if used_names else "None")
            )
            for item in retrieved:
                params_str = item.get("parameters") or "none"
                st.markdown(
                    f"- **{item['module']}** (`{item['file']}`) — score: `{item['score']}` | "
                    f"params: `{params_str}` | ports: `{item['ports']}`"
                )
                with st.expander(f"View snippet: {item['module']} ({item['file']})"):
                    st.code(item["code"], language="verilog")

    check_col1, check_col2 = st.columns(2)
    with check_col1:
        _render_status_card("Verilog-2001 Syntax (`iverilog -g2001`)", syntax_rep)
    with check_col2:
        _render_status_card("Simulation (`vvp`)", sim_rep)
        if sim_rep.get("vcd_data"):
            vcd_sum = sim_rep.get("vcd_summary") or {}
            with st.expander(
                f"VCD Waveform Summary ({vcd_sum.get('signal_count', 0)} signals, end t={vcd_sum.get('max_time', 0)})"
            ):
                transitions = vcd_sum.get("transitions") or {}
                top_sigs = sorted(transitions.items(), key=lambda kv: kv[1], reverse=True)[:12]
                for sig_name, cnt in top_sigs:
                    st.write(f"- `{sig_name}`: `{cnt}` transitions")
                st.download_button(
                    label="Download Waveform (.vcd)",
                    data=sim_rep["vcd_data"],
                    file_name=f"wave_{tab_label}.vcd",
                    mime="text/plain",
                    key=f"dl_vcd_{tab_label}",
                )

    eda_col1, eda_col2 = st.columns(2)
    with eda_col1:
        _render_status_card("Verilator Lint (`--lint-only -Wall`)", verilator_rep)
    with eda_col2:
        _render_status_card("Yosys Synthesis Check (`proc; check`)", yosys_rep)

    if lint_findings:
        with st.expander(f"Static Verilog-2001 Lint Notes ({len(lint_findings)})", expanded=True):
            for note in lint_findings:
                st.write(f"- {note}")
    else:
        st.caption("Static Verilog-2001 lint checks: no issues flagged.")

    st.subheader("Generated RTL")
    st.code(rtl_code, language="verilog")

    st.subheader("Generated Testbench")
    st.code(tb_code, language="verilog")

    col1, col2, col3, col4 = st.columns(4)
    with col1:
        st.download_button(
            label="Download RTL (.v)",
            data=rtl_code,
            file_name=f"draft_{tab_label}.v",
            mime="text/plain",
            key=f"dl_rtl_{tab_label}",
            use_container_width=True,
        )
    with col2:
        st.download_button(
            label="Download Testbench (_tb.v)",
            data=tb_code,
            file_name=f"draft_{tab_label}_tb.v",
            mime="text/plain",
            key=f"dl_tb_{tab_label}",
            use_container_width=True,
        )
    with col3:
        st.download_button(
            label="Download Report (.md)",
            data=build_markdown_report(tab_label, result),
            file_name=f"report_{tab_label}.md",
            mime="text/markdown",
            key=f"dl_md_{tab_label}",
            use_container_width=True,
        )
    with col4:
        if st.button("Save to outputs/", key=f"save_out_{tab_label}", use_container_width=True):
            saved = save_outputs(f"draft_{tab_label}", result)
            st.success(f"Saved to `{saved['rtl'].parent.name}/{saved['rtl'].name}`")


def main() -> None:
    st.set_page_config(page_title="Local RTL-Assistant (RAG Demo)", layout="wide")
    st.title("Local RTL-Assistant — Spec-to-RTL RAG Demo")
    st.caption(
        "Synthetic public demo only. Draft RTL must be reviewed and verified by an RTL engineer before use."
    )

    with st.sidebar:
        st.header("Local Configuration")
        st.info(f"Local Ollama endpoint: `{OLLAMA_HOST}`")
        st.caption(
            "Note: Local endpoint configuration and telemetry flags do not by themselves prove "
            "a machine is physically air-gapped."
        )
        st.write(f"**LLM model:** `{LLM_MODEL}`")
        st.write(f"**Embed model:** `{EMBED_MODEL}`")

        env_status = check_environment()
        with st.expander("Environment & Tooling Status", expanded=False):
            st.write(f"- **Ollama server:** {'Online' if env_status['ollama_reachable'] else 'Offline'}")
            st.write(f"- **LLM ready:** {'Yes' if env_status['llm_ready'] else 'No'}")
            st.write(f"- **Embed model ready:** {'Yes' if env_status['embed_ready'] else 'No'}")
            st.write(f"- **iverilog:** {'Installed' if env_status['iverilog'] else 'Not found'}")
            st.write(f"- **vvp:** {'Installed' if env_status['vvp'] else 'Not found'}")
            st.write(f"- **verilator:** {'Installed' if env_status.get('verilator') else 'Not found'}")
            st.write(f"- **yosys:** {'Installed' if env_status.get('yosys') else 'Not found'}")
            st.write(f"- **Repo modules:** `{env_status.get('repo_modules', 0)}`")
            st.write(f"- **Indexed modules:** `{env_status['indexed_modules']}`")
            if env_status["error"]:
                st.caption(f"Ollama note: {env_status['error']}")

        st.divider()
        st.header("Generation Settings")
        top_k = st.slider("Retrieved IP count (TOP_K)", min_value=1, max_value=8, value=TOP_K)
        temperature = st.slider("Temperature", min_value=0.0, max_value=0.8, value=float(TEMPERATURE), step=0.05)
        run_sim = st.checkbox("Run `vvp` simulation after compile", value=True)
        compare_plain = st.checkbox("Compare against Plain AI (No Repo)", value=True)

        st.divider()
        st.header("Repository Index")
        if st.button("Re-index Sample Repo", use_container_width=True):
            try:
                stats = build_index()
                st.success(
                    f"Indexed {stats['files']} files, {stats['modules']} modules, {stats['chunks']} chunks."
                )
            except Exception as exc:
                st.error(f"Indexing error: {exc}")

        catalog = get_catalog()
        with st.expander(f"Indexed IP Catalog ({len(catalog)} modules)"):
            if not catalog:
                st.caption("No indexed modules yet. Click 'Re-index Sample Repo'.")
            else:
                for item in catalog:
                    st.markdown(f"**`{item['module']}`** (`{item['file']}`)")
                    if item.get("description"):
                        st.caption(item["description"])

    if "spec_text" not in st.session_state:
        st.session_state["spec_text"] = ""

    workbench_tab, explorer_tab = st.tabs(["Spec-to-RTL Workbench", "IP Library Explorer"])

    with explorer_tab:
        st.subheader("Sample Repository IP Library")
        repo_mods = scan_repo()
        if not repo_mods:
            st.info(f"No Verilog modules found in `{REPO_DIR}`.")
        else:
            exp_col1, exp_col2 = st.columns([2, 1])
            with exp_col1:
                ip_filter = st.text_input("Filter IPs by name, port, or description", placeholder="e.g. axi, uart, fifo, crc")
            with exp_col2:
                st.write("")
                st.write("")
                run_batch = st.button("Verify All Repo IPs (Batch)", use_container_width=True)

            if run_batch:
                batch_rows = []
                with st.spinner(f"Compiling & simulating {len(repo_mods)} IPs..."):
                    for m in repo_mods:
                        rtl_s = m["code"]
                        tb_s = (REPO_DIR / m["tb_file"]).read_text(encoding="utf-8") if m["tb_file"] else ""
                        syn_r = syntax_check(rtl_s, "")
                        sim_r = simulate_rtl(rtl_s, tb_s) if tb_s else {"status": "no-tb"}
                        batch_rows.append(
                            {
                                "Module": m["module"],
                                "File": m["file"],
                                "Submodules": m.get("submodules") or "-",
                                "Syntax": syn_r["status"],
                                "Simulation": sim_r["status"],
                            }
                        )
                st.dataframe(batch_rows, use_container_width=True, hide_index=True)

            filtered_mods = [
                m
                for m in repo_mods
                if not ip_filter.strip()
                or ip_filter.strip().lower()
                in f"{m['module']} {m['description']} {m['ports']} {m.get('submodules', '')}".lower()
            ]
            if not filtered_mods:
                st.warning("No IPs match that filter.")
            else:
                mod_names = [m["module"] for m in filtered_mods]
                selected_name = st.selectbox(f"Select IP Module ({len(filtered_mods)} shown)", mod_names)
                selected_mod = next(m for m in filtered_mods if m["module"] == selected_name)

                st.markdown(f"**File:** `{selected_mod['file']}` | **Testbench:** `{selected_mod['tb_file'] or 'None'}`")
                if selected_mod.get("description"):
                    st.info(selected_mod["description"])
                st.write(f"**Parameters:** `{selected_mod['parameters'] or 'none'}`")
                st.write(f"**Ports:** `{selected_mod['ports'] or 'none'}`")
                if selected_mod.get("submodules"):
                    st.write(f"**Submodules:** `{selected_mod['submodules']}`")

                with st.expander("Verilog-2001 Instantiation Template", expanded=False):
                    st.code(
                        generate_port_instantiation(selected_name, rtl=selected_mod["code"]),
                        language="verilog",
                    )

                if st.button("Run Live Verification (iverilog + vvp + Verilator + Yosys)", key="verify_ip_btn"):
                    rtl_src = selected_mod["code"]
                    tb_src = (
                        (REPO_DIR / selected_mod["tb_file"]).read_text(encoding="utf-8")
                        if selected_mod["tb_file"]
                        else ""
                    )
                    c1, c2 = st.columns(2)
                    with c1:
                        _render_status_card("iverilog -g2001", syntax_check(rtl_src, tb_src))
                        _render_status_card("Verilator Lint", verilator_lint(rtl_src))
                    with c2:
                        sim_live = simulate_rtl(rtl_src, tb_src, dump_vcd=True)
                        _render_status_card("vvp Simulation", sim_live)
                        if sim_live.get("vcd_data"):
                            st.download_button(
                                label="Download IP Waveform (.vcd)",
                                data=sim_live["vcd_data"],
                                file_name=f"{selected_name}.vcd",
                                mime="text/plain",
                                key=f"dl_ip_vcd_{selected_name}",
                            )
                        _render_status_card("Yosys Synthesis", yosys_synth_check(rtl_src))

                with st.expander("View Module RTL Source", expanded=True):
                    st.code(selected_mod["code"], language="verilog")
                if selected_mod["tb_file"]:
                    with st.expander("View Self-Checking Testbench"):
                        st.code((REPO_DIR / selected_mod["tb_file"]).read_text(encoding="utf-8"), language="verilog")

    with workbench_tab:
        st.subheader("1. Load or Enter Specification")
        btn_col1, btn_col2, sel_col = st.columns([1, 1, 2])
        with btn_col1:
            if st.button("Load spec_uart_ctrl.txt (RAG Match)", use_container_width=True):
                spec_path = SPECS_DIR / "spec_uart_ctrl.txt"
                st.session_state["spec_text"] = spec_path.read_text(encoding="utf-8") if spec_path.exists() else ""
        with btn_col2:
            if st.button("Load spec_no_match.txt (No Repo Match)", use_container_width=True):
                spec_path = SPECS_DIR / "spec_no_match.txt"
                st.session_state["spec_text"] = spec_path.read_text(encoding="utf-8") if spec_path.exists() else ""
        with sel_col:
            sample_specs = _list_sample_specs()
            if sample_specs:
                spec_names = ["(Choose any sample spec...)"] + [p.name for p in sample_specs]
                chosen = st.selectbox("Sample Specifications", spec_names, label_visibility="collapsed")
                if chosen != "(Choose any sample spec...)" and st.button("Load Selected Spec", use_container_width=True):
                    st.session_state["spec_text"] = (SPECS_DIR / chosen).read_text(encoding="utf-8")

        uploaded = st.file_uploader(
            "Or upload a specification (.txt or text-based .pdf; image-only scanned PDFs are not supported)",
            type=["txt", "pdf"],
        )
        if uploaded is not None:
            try:
                st.session_state["spec_text"] = _read_uploaded_spec(uploaded)
            except Exception as exc:
                st.error(str(exc))

        spec_input = st.text_area(
            "Specification Text",
            key="spec_text",
            height=260,
            placeholder="Paste a Verilog-2001 module specification or load one of the sample specs above...",
        )

        btn_label = "Generate RTL (RAG vs Plain AI)" if compare_plain else "Generate RTL (RAG Only)"
        act_col1, act_col2 = st.columns([2, 1])
        with act_col1:
            gen_clicked = st.button(btn_label, type="primary", use_container_width=True)
        with act_col2:
            preview_clicked = st.button("Preview Retrieved IPs", use_container_width=True)

        if preview_clicked:
            if not spec_input.strip():
                st.error("Specification is empty. Please enter or load a specification first.")
            else:
                hits = retrieve(spec_input, top_k=top_k)
                if not hits:
                    st.info("No matching repository IPs found for this specification.")
                else:
                    st.subheader(f"Retrieval Preview ({len(hits)} matches)")
                    for hit in hits:
                        st.markdown(
                            f"- **{hit['module']}** (`{hit['file']}`) — score: `{hit['score']}` | ports: `{hit['ports']}`"
                        )

        if gen_clicked:
            if not spec_input.strip():
                st.error("Specification is empty. Please enter or load a specification first.")
            else:
                try:
                    status_box = st.empty()

                    def _progress(msg: str) -> None:
                        status_box.info(msg)

                    with st.spinner("Running local RTL-Assistant pipeline..."):
                        rag_result = generate_rtl(
                            spec_input,
                            use_rag=True,
                            top_k=top_k,
                            temperature=temperature,
                            run_sim=run_sim,
                            progress_cb=_progress,
                        )
                        plain_result = (
                            generate_rtl(
                                spec_input,
                                use_rag=False,
                                top_k=top_k,
                                temperature=temperature,
                                run_sim=run_sim,
                                progress_cb=_progress,
                            )
                            if compare_plain
                            else None
                        )
                    status_box.empty()
                    st.session_state["rag_result"] = rag_result
                    st.session_state["plain_result"] = plain_result
                except Exception as exc:
                    st.error(f"Generation failed: {exc}")

        if "rag_result" in st.session_state:
            rag_res = st.session_state["rag_result"]
            plain_res = st.session_state.get("plain_result")

            if plain_res is not None:
                m1, m2, m3, m4 = st.columns(4)
                m1.metric("RAG Syntax", rag_res["syntax_report"]["status"].upper())
                m2.metric("Plain AI Syntax", plain_res["syntax_report"]["status"].upper())
                m3.metric("RAG Reused IPs", len(_count_reused_modules(rag_res)))
                m4.metric("RAG Lint Notes", len(rag_res.get("lint_findings", [])))

                tab_rag, tab_plain = st.tabs(["With Repo Knowledge (RAG)", "Plain AI (No Repo)"])
                with tab_rag:
                    _render_result_tab("rag", rag_res, show_rag_details=True)
                with tab_plain:
                    _render_result_tab("plain", plain_res, show_rag_details=False)
            else:
                _render_result_tab("rag", rag_res, show_rag_details=True)


if __name__ == "__main__":
    main()
