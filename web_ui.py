"""Minimal custom web UI server for RTL-Assistant (Starlette + Uvicorn, 100% offline)."""

import asyncio
from pathlib import Path
import uvicorn
from starlette.applications import Starlette
from starlette.responses import FileResponse, JSONResponse, PlainTextResponse
from starlette.routing import Route

import config  # noqa: F401
from indexer import build_index, scan_repo
from rtl_agent import (
    build_markdown_report,
    check_environment,
    extract_rtl_summary,
    generate_port_instantiation,
    generate_rtl,
    lint_rtl,
    parse_vcd_waves,
    retrieve,
    save_outputs,
    simulate_rtl,
    syntax_check,
    verilator_lint,
    yosys_synth_check,
)

STATIC_DIR = Path(__file__).resolve().parent / "static"


async def homepage(_request):
    return FileResponse(STATIC_DIR / "index.html")


async def api_status(_request):
    status = await asyncio.to_thread(check_environment)
    status["airgap_config"] = {
        "ollama_local": config.OLLAMA_HOST.startswith("http://127.0.0.1") or config.OLLAMA_HOST.startswith("http://localhost"),
        "telemetry_disabled": True,
        "offline_hf": True,
        "local_db": str(config.DB_DIR.name),
    }
    return JSONResponse(status)


async def api_specs(_request):
    specs = []
    if config.SPECS_DIR.is_dir():
        for p in sorted(config.SPECS_DIR.glob("*.txt")):
            specs.append({"name": p.name, "stem": p.stem, "text": p.read_text(encoding="utf-8")})
    return JSONResponse({"specs": specs})


async def api_ips(_request):
    mods = await asyncio.to_thread(scan_repo)
    items = []
    for m in mods:
        tb_code = ""
        if m.get("tb_file"):
            tb_path = config.REPO_DIR / m["tb_file"]
            if tb_path.is_file():
                tb_code = tb_path.read_text(encoding="utf-8")
        items.append(
            {
                "module": m["module"],
                "file": m["file"],
                "tb_file": m["tb_file"],
                "parameters": m["parameters"],
                "ports": m["ports"],
                "submodules": m["submodules"],
                "description": m["description"],
                "code": m["code"],
                "tb_code": tb_code,
                "instantiation": generate_port_instantiation(m["module"], rtl=m["code"]),
            }
        )
    return JSONResponse({"modules": items})


async def api_index(request):
    body = await request.json() if request.headers.get("content-type", "").startswith("application/json") else {}
    include_tb = bool(body.get("include_tb", False))
    stats = await asyncio.to_thread(build_index, include_tb)
    return JSONResponse({"ok": True, "stats": stats})


async def api_verify_ip(request):
    body = await request.json()
    mod_name = str(body.get("module", "")).strip()
    mods = await asyncio.to_thread(scan_repo)
    target = next((m for m in mods if m["module"] == mod_name), None)
    if not target:
        return JSONResponse({"error": f"Module '{mod_name}' not found"}, status_code=404)

    rtl_src = target["code"]
    tb_src = ""
    if target.get("tb_file"):
        tb_path = config.REPO_DIR / target["tb_file"]
        if tb_path.is_file():
            tb_src = tb_path.read_text(encoding="utf-8")

    syn, vlint, yosys, sim = await asyncio.gather(
        asyncio.to_thread(syntax_check, rtl_src, tb_src),
        asyncio.to_thread(verilator_lint, rtl_src),
        asyncio.to_thread(yosys_synth_check, rtl_src),
        asyncio.to_thread(simulate_rtl, rtl_src, tb_src, 10, True) if tb_src else asyncio.sleep(0, result={"status": "skipped", "message": "No testbench"}),
    )
    lints = lint_rtl(rtl_src)
    waves = parse_vcd_waves(sim.get("vcd_data", "")) if sim.get("vcd_data") else {"max_time": 0, "signals": []}
    return JSONResponse(
        {
            "module": mod_name,
            "syntax": syn,
            "verilator": vlint,
            "yosys": yosys,
            "sim": sim,
            "lint_notes": lints,
            "waves": waves,
        }
    )


async def api_verify_all(_request):
    mods = await asyncio.to_thread(scan_repo)

    def _run_batch():
        rows = []
        for m in mods:
            tb_src = ""
            if m.get("tb_file"):
                tb_path = config.REPO_DIR / m["tb_file"]
                if tb_path.is_file():
                    tb_src = tb_path.read_text(encoding="utf-8")
            syn = syntax_check(m["code"], tb_src)
            sim = simulate_rtl(m["code"], tb_src) if tb_src else {"status": "no-tb"}
            vlint = verilator_lint(m["code"])
            rows.append(
                {
                    "module": m["module"],
                    "file": m["file"],
                    "syntax": syn["status"],
                    "sim": sim["status"],
                    "verilator": vlint["status"],
                }
            )
        return rows

    rows = await asyncio.to_thread(_run_batch)
    return JSONResponse({"rows": rows})


async def api_retrieve(request):
    body = await request.json()
    spec_text = str(body.get("spec", "")).strip()
    top_k = int(body.get("top_k", config.TOP_K))
    if not spec_text:
        return JSONResponse({"hits": []})
    hits = await asyncio.to_thread(retrieve, spec_text, top_k)
    return JSONResponse({"hits": hits})


async def api_generate(request):
    body = await request.json()
    spec_text = str(body.get("spec", "")).strip()
    mode = str(body.get("mode", "rag"))  # "rag" or "compare"
    run_sim = bool(body.get("run_sim", True))
    spec_name = str(body.get("spec_name", "custom_design"))

    if not spec_text:
        return JSONResponse({"error": "Specification cannot be empty."}, status_code=400)

    if mode == "compare":
        rag_res, plain_res = await asyncio.gather(
            asyncio.to_thread(generate_rtl, spec_text, True, run_sim),
            asyncio.to_thread(generate_rtl, spec_text, False, run_sim),
        )
        for r, tag in [(rag_res, spec_name), (plain_res, f"{spec_name}_plain")]:
            r["markdown_report"] = build_markdown_report(tag, r)
            r["summary"] = extract_rtl_summary(r.get("rtl", ""))
            vcd = (r.get("sim_report") or {}).get("vcd_data", "")
            r["waves"] = parse_vcd_waves(vcd) if vcd else {"max_time": 0, "signals": []}
        return JSONResponse({"mode": "compare", "rag": rag_res, "plain": plain_res})

    rag_res = await asyncio.to_thread(generate_rtl, spec_text, True, run_sim)
    rag_res["markdown_report"] = build_markdown_report(spec_name, rag_res)
    rag_res["summary"] = extract_rtl_summary(rag_res.get("rtl", ""))
    vcd = (rag_res.get("sim_report") or {}).get("vcd_data", "")
    rag_res["waves"] = parse_vcd_waves(vcd) if vcd else {"max_time": 0, "signals": []}
    saved = await asyncio.to_thread(save_outputs, spec_name, rag_res)
    rag_res["saved_paths"] = {k: str(v) for k, v in saved.items()}
    return JSONResponse({"mode": "rag", "rag": rag_res})


routes = [
    Route("/", homepage),
    Route("/api/status", api_status),
    Route("/api/specs", api_specs),
    Route("/api/ips", api_ips),
    Route("/api/index", api_index, methods=["POST"]),
    Route("/api/verify-ip", api_verify_ip, methods=["POST"]),
    Route("/api/verify-all", api_verify_all, methods=["POST"]),
    Route("/api/retrieve", api_retrieve, methods=["POST"]),
    Route("/api/generate", api_generate, methods=["POST"]),
]

app = Starlette(routes=routes)


if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=8502, log_level="info")
