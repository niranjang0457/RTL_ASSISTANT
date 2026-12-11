"""Command-line interface for RTL-Assistant."""

import argparse
import json
from pathlib import Path
import sys

import config  # noqa: F401
from indexer import build_index, scan_repo
from rtl_agent import (
    check_environment,
    generate_port_instantiation,
    generate_rtl,
    lint_rtl,
    retrieve,
    save_outputs,
    simulate_rtl,
    syntax_check,
    verilator_lint,
    yosys_synth_check,
)


def _cmd_check() -> int:
    status = check_environment()
    print("RTL-Assistant Environment Status")
    print("=" * 40)
    print(f"Ollama reachable : {status['ollama_reachable']} ({config.OLLAMA_HOST})")
    print(f"LLM model ready  : {status['llm_ready']} ({config.LLM_MODEL})")
    print(f"Embed model ready: {status['embed_ready']} ({config.EMBED_MODEL})")
    print(f"iverilog         : {status['iverilog']}")
    print(f"vvp              : {status['vvp']}")
    print(f"verilator        : {status['verilator']}")
    print(f"yosys            : {status['yosys']}")
    print(f"Repo modules     : {status['repo_modules']}")
    print(f"Indexed modules  : {status['indexed_modules']}")
    if status["error"]:
        print(f"Ollama note      : {status['error']}")
    return 0


def _cmd_verify_repo(run_yosys: bool = False, run_verilator: bool = False) -> int:
    modules = scan_repo()
    if not modules:
        print(f"No modules found in {config.REPO_DIR}")
        return 1

    failures = 0
    print(f"Verifying {len(modules)} sample_repo modules...")
    for mod in modules:
        name = mod["module"]
        syn = syntax_check(mod["code"], "")
        lints = lint_rtl(mod["code"])
        tb_rel = mod["tb_file"]
        sim_status = "no-tb"
        if tb_rel:
            tb_code = (config.REPO_DIR / tb_rel).read_text(encoding="utf-8")
            sim = simulate_rtl(mod["code"], tb_code)
            sim_status = sim["status"]
            if sim["status"] not in {"passed", "skipped"}:
                failures += 1
        if syn["status"] not in {"passed", "skipped"}:
            failures += 1

        extra = ""
        if run_yosys:
            yres = yosys_synth_check(mod["code"])
            if yres["status"] not in {"passed", "skipped"}:
                failures += 1
            ystats = yres.get("stats") or {}
            extra += f" | yosys={yres['status']} (cells={ystats.get('cells', '-')})"
        if run_verilator:
            vres = verilator_lint(mod["code"])
            if vres["status"] not in {"passed", "skipped"}:
                failures += 1
            extra += f" | verilator={vres['status']}"
        print(
            f"- {name:<20} | syntax={syn['status']:<7} | sim={sim_status:<7} | lint_notes={len(lints)}{extra}"
        )
    passed_count = len(modules) - failures
    print(f"Summary: {passed_count}/{len(modules)} modules passed all requested checks.")
    return 1 if failures else 0


def _cmd_list_ips(as_json: bool = False) -> int:
    modules = scan_repo()
    if as_json:
        summary = [
            {
                "module": m["module"],
                "file": m["file"],
                "tb_file": m["tb_file"],
                "parameters": m["parameters"],
                "ports": m["ports"],
                "submodules": m["submodules"],
                "description": m["description"],
            }
            for m in modules
        ]
        print(json.dumps(summary, indent=2))
        return 0

    print(f"Sample Repository IP Catalog ({len(modules)} modules)")
    print("=" * 72)
    for m in modules:
        subs = f" | deps={m['submodules']}" if m.get("submodules") else ""
        print(f"- {m['module']:<20} ({m['file']:<22}) | params={m['parameters'] or 'none'}{subs}")
    return 0


def _cmd_retrieve(spec_path: Path, top_k: int) -> int:
    if not spec_path.is_file():
        print(f"Specification file not found: {spec_path}", file=sys.stderr)
        return 1
    spec_text = spec_path.read_text(encoding="utf-8")
    hits = retrieve(spec_text, top_k=top_k)
    print(f"Retrieved {len(hits)} module(s) for {spec_path.name}:")
    for hit in hits:
        print(
            f"- {hit['module']:<20} | score={hit['score']:<6} | file={hit['file']} | ports={hit['ports']}"
        )
    return 0


def _cmd_index(include_tb: bool) -> int:
    stats = build_index(include_tb=include_tb)
    print(f"Indexed {stats['files']} files, {stats['modules']} modules, {stats['chunks']} chunks.")
    return 0


def _cmd_generate(spec_path: Path, use_rag: bool, run_sim: bool, save: bool) -> int:
    if not spec_path.is_file():
        print(f"Specification file not found: {spec_path}", file=sys.stderr)
        return 1
    spec_text = spec_path.read_text(encoding="utf-8")
    res = generate_rtl(
        spec_text,
        use_rag=use_rag,
        run_sim=run_sim,
        progress_cb=lambda msg: print(f"[progress] {msg}"),
    )
    print(f"Syntax   : {res['syntax_report']['status']} - {res['syntax_report']['message']}")
    print(f"Verilator: {res['verilator_report']['status']} - {res['verilator_report']['message']}")
    print(f"Yosys    : {res['yosys_report']['status']} - {res['yosys_report']['message']}")
    print(f"Sim      : {res['sim_report']['status']} - {res['sim_report']['message']}")
    print(f"Lint     : {len(res['lint_findings'])} note(s)")
    if save:
        saved = save_outputs(spec_path.stem, res)
        print(f"Saved    : {saved['rtl']}, {saved['tb']}, {saved['report']}")
    return 0 if res["syntax_report"]["status"] in {"passed", "skipped"} else 1


def _cmd_instantiate(module_name: str) -> int:
    try:
        snippet = generate_port_instantiation(module_name)
    except ValueError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    print(snippet)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="RTL-Assistant CLI")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("check", help="Inspect local Ollama, ChromaDB, and EDA tools.")
    ver_p = sub.add_parser("verify-repo", help="Compile and simulate all sample_repo IPs.")
    ver_p.add_argument("--yosys", action="store_true", help="Also run Yosys synthesis & cell stats.")
    ver_p.add_argument("--verilator", action="store_true", help="Also run Verilator --lint-only.")

    idx_p = sub.add_parser("index", help="Build local ChromaDB index from sample_repo.")
    idx_p.add_argument("--include-tb", action="store_true", help="Also index testbenches.")

    list_p = sub.add_parser("list-ips", help="List all IP modules in sample_repo.")
    list_p.add_argument("--json", action="store_true", help="Output catalog as JSON.")

    inst_p = sub.add_parser("instantiate", help="Print a Verilog-2001 instantiation template for an IP.")
    inst_p.add_argument("module", help="Module name in sample_repo (e.g., fifo_sync).")

    ret_p = sub.add_parser("retrieve", help="Preview RAG/lexical IP retrieval for a specification.")
    ret_p.add_argument("--spec", type=Path, required=True, help="Path to specification .txt file.")
    ret_p.add_argument("--top-k", type=int, default=config.TOP_K, help="Number of top IPs to retrieve.")

    gen_p = sub.add_parser("generate", help="Draft Verilog-2001 RTL from a specification file.")
    gen_p.add_argument("--spec", type=Path, required=True, help="Path to specification .txt file.")
    gen_p.add_argument("--no-rag", action="store_true", help="Disable RAG retrieval (Plain AI baseline).")
    gen_p.add_argument("--sim", action="store_true", help="Run vvp simulation after compilation.")
    gen_p.add_argument("--save", action="store_true", help="Save outputs to outputs/ directory.")

    args = parser.parse_args()
    if args.command == "check":
        return _cmd_check()
    if args.command == "verify-repo":
        return _cmd_verify_repo(run_yosys=args.yosys, run_verilator=args.verilator)
    if args.command == "index":
        return _cmd_index(include_tb=args.include_tb)
    if args.command == "list-ips":
        return _cmd_list_ips(as_json=args.json)
    if args.command == "instantiate":
        return _cmd_instantiate(module_name=args.module)
    if args.command == "retrieve":
        return _cmd_retrieve(spec_path=args.spec, top_k=args.top_k)
    if args.command == "generate":
        return _cmd_generate(
            spec_path=args.spec,
            use_rag=not args.no_rag,
            run_sim=args.sim,
            save=args.save,
        )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
