"""Local RAG retrieval, Verilog-2001 syntax/lint/simulation checking, and RTL drafting agent."""

from datetime import datetime
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from typing import Any, Callable

import config  # noqa: F401 - ensures telemetry/offline env vars are set first
from indexer import (
    _embed_text,
    _extract_parameters,
    _extract_ports,
    _extract_submodules,
    _strip_comments,
    scan_repo,
)

try:
    import chromadb
    from chromadb.config import Settings
except ImportError:
    chromadb = None  # type: ignore[assignment]
    Settings = None  # type: ignore[assignment]

try:
    import ollama
except ImportError:
    ollama = None  # type: ignore[assignment]


DRAFT_WARNING = (
    "Draft RTL only: must be reviewed, simulated, and verified by an RTL engineer before use."
)

_SV_ONLY_PATTERNS: list[tuple[str, str]] = [
    (r"\blogic\b", "SystemVerilog keyword `logic` detected (use `wire`/`reg` for Verilog-2001)."),
    (r"\balways_ff\b", "SystemVerilog `always_ff` detected (use `always @(posedge ...)`)."),
    (r"\balways_comb\b", "SystemVerilog `always_comb` detected (use `always @(*)`)."),
    (r"\balways_latch\b", "SystemVerilog `always_latch` detected."),
    (r"\benum\b", "SystemVerilog `enum` detected (use `localparam` in Verilog-2001)."),
    (r"\btypedef\b", "SystemVerilog `typedef` detected."),
    (r"\$clog2\b", "SystemVerilog `$clog2` detected (use a Verilog-2001 `clog2_v2k` function)."),
    (r"\binterface\b", "SystemVerilog `interface` detected."),
]


def _get_collection() -> Any:
    """Return the persisted ChromaDB collection, or None if missing."""
    if chromadb is None or not Path(config.DB_DIR).exists():
        return None
    try:
        client = chromadb.PersistentClient(
            path=str(config.DB_DIR),
            settings=Settings(anonymized_telemetry=False),
        )
        return client.get_collection(name=config.COLLECTION_NAME)
    except Exception:
        return None


def _get_indexed_catalog(collection: Any) -> list[dict[str, str]]:
    """Build a compact catalog of indexed modules and their ports/parameters."""
    if collection is None:
        return []
    data = collection.get(include=["metadatas"])
    metadatas = data.get("metadatas") or []
    seen: set[str] = set()
    catalog: list[dict[str, str]] = []
    for meta in metadatas:
        if not meta:
            continue
        mod = str(meta.get("module", ""))
        if mod and mod not in seen:
            seen.add(mod)
            catalog.append(
                {
                    "module": mod,
                    "file": str(meta.get("file", "")),
                    "ports": str(meta.get("ports", "")),
                    "parameters": str(meta.get("parameters", "")),
                    "submodules": str(meta.get("submodules", "")),
                    "description": str(meta.get("description", "")),
                }
            )
    return sorted(catalog, key=lambda item: item["module"])


def get_catalog() -> list[dict[str, str]]:
    """Return the currently indexed IP module catalog."""
    return _get_indexed_catalog(_get_collection())


def check_environment() -> dict[str, Any]:
    """Inspect local Ollama server, installed models, EDA tools, and ChromaDB index."""
    status: dict[str, Any] = {
        "iverilog": bool(shutil.which("iverilog")),
        "vvp": bool(shutil.which("vvp")),
        "verilator": bool(shutil.which("verilator")),
        "yosys": bool(shutil.which("yosys")),
        "ollama_reachable": False,
        "ollama_models": [],
        "llm_ready": False,
        "embed_ready": False,
        "indexed_modules": len(get_catalog()),
        "repo_modules": len(scan_repo()),
        "error": "",
    }
    if ollama is None:
        status["error"] = "Python package `ollama` is not installed."
        return status
    try:
        client = ollama.Client(host=config.OLLAMA_HOST)
        resp = client.list()
        raw_models = resp.get("models", []) if isinstance(resp, dict) else getattr(resp, "models", []) or []
        names: list[str] = []
        for m in raw_models:
            name = m.get("model") or m.get("name") if isinstance(m, dict) else getattr(m, "model", None) or getattr(m, "name", None)
            if name:
                names.append(str(name))
        status["ollama_reachable"] = True
        status["ollama_models"] = names
        status["llm_ready"] = any(m == config.LLM_MODEL or m.startswith(f"{config.LLM_MODEL}:") for m in names)
        status["embed_ready"] = any(
            m == config.EMBED_MODEL or m.startswith(f"{config.EMBED_MODEL}:") for m in names
        )
    except Exception as exc:
        status["error"] = str(exc)
    return status


def _ensure_trailing_newline(text: str) -> str:
    """Ensure source text ends with a newline so POSIX-strict tools (e.g. Verilator) do not warn."""
    return text if text.endswith("\n") else f"{text}\n"


def _lexical_retrieve(spec_text: str, top_k: int) -> list[dict[str, Any]]:
    """Fallback lexical retrieval over `sample_repo` when ChromaDB/Ollama is unavailable."""
    tokens = {tok.lower() for tok in re.findall(r"[A-Za-z0-9_]{3,}", spec_text)}
    if not tokens:
        return []
    scored: list[dict[str, Any]] = []
    for mod in scan_repo():
        mod_name = mod["module"]
        if re.search(rf"\b{re.escape(mod_name)}\b", spec_text):
            score = 1.0
        else:
            name_tokens = set(re.findall(r"[A-Za-z0-9_]{3,}", mod_name.lower()))
            desc_tokens = set(re.findall(r"[A-Za-z0-9_]{3,}", mod["description"].lower()))
            port_tokens = set(re.findall(r"[A-Za-z0-9_]{3,}", f"{mod['ports']} {mod['parameters']}".lower()))
            hay_tokens = name_tokens | desc_tokens | port_tokens
            overlap = len(tokens & hay_tokens)
            if overlap == 0:
                continue
            weighted = (
                2.0 * len(tokens & name_tokens)
                + 1.5 * len(tokens & desc_tokens)
                + 0.75 * len(tokens & port_tokens)
            )
            score = round(min(0.95, weighted / max(4.0, len(hay_tokens) * 0.45)), 4)
        scored.append(
            {
                "file": mod["file"],
                "module": mod_name,
                "ports": mod["ports"],
                "parameters": mod["parameters"],
                "submodules": mod.get("submodules", ""),
                "description": mod["description"],
                "code": mod["code"],
                "score": score,
            }
        )
    scored.sort(key=lambda item: item["score"], reverse=True)
    return scored[:top_k]


def _expand_submodule_dependencies(
    selected: list[dict[str, Any]],
    catalog_by_name: dict[str, dict[str, Any]],
    limit: int,
) -> list[dict[str, Any]]:
    """Append direct submodule dependencies of retrieved IPs if capacity remains."""
    seen = {item["module"] for item in selected}
    expanded = list(selected)
    for item in selected:
        subs_raw = item.get("submodules", "")
        for sub_name in [s.strip() for s in subs_raw.split(",") if s.strip()]:
            if len(expanded) >= limit:
                return expanded
            if sub_name not in seen and sub_name in catalog_by_name:
                dep = dict(catalog_by_name[sub_name])
                dep["score"] = round(min(item["score"], 0.75), 4)
                expanded.append(dep)
                seen.add(sub_name)
    return expanded


def retrieve(spec_text: str, top_k: int = config.TOP_K) -> list[dict[str, Any]]:
    """Retrieve relevant RTL modules via exact name match + local vector search (with lexical fallback)."""
    if not spec_text.strip():
        return []
    collection = _get_collection()
    if collection is None:
        return _lexical_retrieve(spec_text, top_k=top_k)

    total_docs = collection.count()
    if total_docs == 0:
        return _lexical_retrieve(spec_text, top_k=top_k)

    results_by_mod: dict[tuple[str, str], dict[str, Any]] = {}
    catalog_by_name: dict[str, dict[str, Any]] = {}

    # 1. Exact module-name matching against the specification text.
    all_items = collection.get(include=["documents", "metadatas"])
    all_docs = all_items.get("documents") or []
    all_metas = all_items.get("metadatas") or []
    for doc, meta in zip(all_docs, all_metas):
        if not meta:
            continue
        mod_name = str(meta.get("module", ""))
        file_name = str(meta.get("file", ""))
        entry = {
            "file": file_name,
            "module": mod_name,
            "ports": str(meta.get("ports", "")),
            "parameters": str(meta.get("parameters", "")),
            "submodules": str(meta.get("submodules", "")),
            "description": str(meta.get("description", "")),
            "code": doc,
            "score": 1.0,
        }
        if mod_name and mod_name not in catalog_by_name:
            catalog_by_name[mod_name] = entry
        if mod_name and re.search(rf"\b{re.escape(mod_name)}\b", spec_text):
            key = (file_name, mod_name)
            if key not in results_by_mod:
                results_by_mod[key] = entry

    # 2. Vector similarity search using local Ollama embeddings (fallback to lexical if offline).
    if ollama is not None:
        try:
            ollama_client = ollama.Client(host=config.OLLAMA_HOST)
            query_emb = _embed_text(ollama_client, spec_text)
            n_results = min(max(1, top_k * 2), total_docs)
            query_res = collection.query(
                query_embeddings=[query_emb],
                n_results=n_results,
                include=["documents", "metadatas", "distances"],
            )
            q_docs = (query_res.get("documents") or [[]])[0]
            q_metas = (query_res.get("metadatas") or [[]])[0]
            q_dists = (query_res.get("distances") or [[]])[0]

            for doc, meta, dist in zip(q_docs, q_metas, q_dists):
                if not meta:
                    continue
                mod_name = str(meta.get("module", ""))
                file_name = str(meta.get("file", ""))
                sim_score = round(max(0.0, 1.0 - float(dist)), 4)
                key = (file_name, mod_name)
                if key not in results_by_mod or sim_score > results_by_mod[key]["score"]:
                    results_by_mod[key] = {
                        "file": file_name,
                        "module": mod_name,
                        "ports": str(meta.get("ports", "")),
                        "parameters": str(meta.get("parameters", "")),
                        "submodules": str(meta.get("submodules", "")),
                        "description": str(meta.get("description", "")),
                        "code": doc,
                        "score": sim_score,
                    }
        except RuntimeError:
            for item in _lexical_retrieve(spec_text, top_k=top_k):
                key = (item["file"], item["module"])
                if key not in results_by_mod:
                    results_by_mod[key] = item

    ranked = sorted(results_by_mod.values(), key=lambda item: item["score"], reverse=True)[:top_k]
    return _expand_submodule_dependencies(ranked, catalog_by_name, limit=top_k + 2)


def _extract_always_blocks(cleaned_rtl: str) -> list[tuple[str, str]]:
    """Extract `(sensitivity, body)` pairs for `always @(...) begin ... end` blocks."""
    blocks: list[tuple[str, str]] = []
    pattern = re.compile(r"\balways\s*@\s*\(([^)]*)\)\s*begin\b")
    for match in pattern.finditer(cleaned_rtl):
        sens = match.group(1)
        pos = match.end()
        depth = 1
        for tok in re.finditer(r"\b(?:begin|end)\b", cleaned_rtl[pos:]):
            if tok.group(0) == "begin":
                depth += 1
            else:
                depth -= 1
                if depth == 0:
                    body = cleaned_rtl[pos : pos + tok.start()]
                    blocks.append((sens, body))
                    break
    return blocks


def lint_rtl(rtl: str) -> list[str]:
    """Run static Verilog-2001 style and synthesizability checks on generated RTL."""
    if not rtl.strip():
        return ["RTL code is empty."]

    findings: list[str] = []
    cleaned = _strip_comments(rtl)

    for pattern, message in _SV_ONLY_PATTERNS:
        if re.search(pattern, cleaned):
            findings.append(message)

    if re.search(r"\balways(?:_ff)?\s*@\s*\(\s*posedge\b", cleaned) and not re.search(r"\bi_(?:[a-z]+_)*rst_n\b", cleaned):
        findings.append("Sequential logic detected without standard active-low reset `i_rst_n`.")

    case_count = len(re.findall(r"\bcase\s*\(", cleaned))
    default_count = len(re.findall(r"\bdefault\s*:", cleaned))
    if case_count > default_count:
        findings.append("One or more `case` statements may be missing a `default:` branch.")

    for sens, body in _extract_always_blocks(cleaned):
        is_seq = bool(re.search(r"\b(?:posedge|negedge)\b", sens))
        is_comb = sens.strip() in {"*", "* "}
        # Strip `for (...)` headers (supporting one level of nested parens) before checking assignments
        body_no_for = re.sub(r"\bfor\s*\((?:[^()]|\([^()]*\))*\)", "", body)
        if is_seq:
            if re.search(r"(?<![<>=!])=(?!=)", body_no_for):
                findings.append(
                    "Blocking assignment (`=`) found inside sequential `always @(posedge ...)` block (prefer `<=`)."
                )
        elif is_comb:
            if "<=" in body_no_for:
                findings.append(
                    "Non-blocking assignment (`<=`) found inside combinational `always @(*)` block (prefer `=`)."
                )
        else:
            findings.append(
                f"Explicit combinational sensitivity list `@({sens.strip()})` detected (prefer `always @(*)` to avoid latch/mismatch bugs)."
            )

    if len(re.findall(r"\bmodule\b", cleaned)) != len(re.findall(r"\bendmodule\b", cleaned)):
        findings.append("Unbalanced `module` / `endmodule` count detected.")

    if re.search(r"\binitial\b", cleaned):
        findings.append("Non-synthesizable `initial` block detected in RTL module.")

    if re.search(r"(?:^|[^\w$'])#\s*\d+", cleaned, re.MULTILINE):
        findings.append("Time-delay `#` statement detected in RTL (non-synthesizable outside testbenches).")

    if re.search(r"\$(?:display|monitor|finish|stop)\b", cleaned):
        findings.append("Simulation system task (`$display`/`$finish`/`$stop`) detected in RTL.")

    # Deduplicate while preserving order
    return list(dict.fromkeys(findings))


def extract_port_details(rtl: str) -> list[dict[str, str]]:
    """Parse Verilog-2001 port declarations into direction, width, and name."""
    if not rtl.strip():
        return []
    cleaned = _strip_comments(rtl)
    details: list[dict[str, str]] = []
    seen: set[str] = set()
    pattern = re.compile(
        r"\b(input|output|inout)\s+(?:wire\s+|reg\s+|signed\s+)*(\[[^\]\n]+\])?\s*([A-Za-z_][A-Za-z0-9_$,\s]*)"
    )
    for m in pattern.finditer(cleaned):
        direction = m.group(1)
        width = (m.group(2) or "").strip() or "1"
        raw_names = m.group(3).split(")")[0].split(";")[0]
        for token in raw_names.split(","):
            name = token.strip()
            if name and re.match(r"^[A-Za-z_][A-Za-z0-9_$]*$", name) and name not in seen:
                seen.add(name)
                details.append({"name": name, "dir": direction, "width": width})
    return details


def get_tool_versions() -> dict[str, str]:
    """Return single-line version strings for installed local EDA tools."""
    versions: dict[str, str] = {}
    cmds = {
        "iverilog": ["iverilog", "-V"],
        "verilator": ["verilator", "--version"],
        "yosys": ["yosys", "-V"],
    }
    for name, cmd in cmds.items():
        exe = shutil.which(cmd[0])
        if not exe:
            versions[name] = "not installed"
            continue
        try:
            proc = subprocess.run([exe, *cmd[1:]], capture_output=True, text=True, timeout=3, check=False)
            first_line = (proc.stdout or proc.stderr or "").strip().splitlines()[0]
            versions[name] = first_line[:80]
        except Exception:
            versions[name] = "available"
    return versions


def compute_bel_compliance(
    rtl: str,
    syn: dict[str, Any] | None = None,
    ver: dict[str, Any] | None = None,
    yosys: dict[str, Any] | None = None,
    sim: dict[str, Any] | None = None,
    lint_notes: list[str] | None = None,
) -> dict[str, Any]:
    """Compute a BEL Defence Verilog-2001 compliance scorecard (0-100)."""
    syn = syn or {}
    ver = ver or {}
    yosys = yosys or {}
    sim = sim or {}
    lint_notes = lint_notes if lint_notes is not None else lint_rtl(rtl)
    ports = _extract_ports(rtl) if rtl.strip() else []

    checks: list[dict[str, str]] = [
        {
            "id": "iverilog",
            "label": "iverilog -g2001 Compile",
            "status": "pass" if syn.get("status") == "passed" else ("skip" if syn.get("status") == "skipped" else "fail"),
            "weight": 20,
        },
        {
            "id": "verilator",
            "label": "Verilator Strict Lint",
            "status": "pass" if ver.get("status") == "passed" else ("skip" if ver.get("status") == "skipped" else "fail"),
            "weight": 15,
        },
        {
            "id": "yosys",
            "label": "Yosys Synthesis Check",
            "status": "pass" if yosys.get("status") == "passed" else ("skip" if yosys.get("status") == "skipped" else "fail"),
            "weight": 15,
        },
        {
            "id": "sim",
            "label": "Self-Checking Simulation",
            "status": "pass" if sim.get("status") == "passed" else ("skip" if sim.get("status") in ("skipped", "no-tb", None) else "fail"),
            "weight": 20,
        },
        {
            "id": "rst_n",
            "label": "Active-Low Reset (i_rst_n)",
            "status": "pass" if ("i_rst_n" in ports or not any("i_rst_n" in n for n in lint_notes)) else "warn",
            "weight": 10,
        },
        {
            "id": "port_prefix",
            "label": "BEL Port Naming (i_ / o_)",
            "status": "pass" if ports and all(p.startswith(("i_", "o_", "io_")) for p in ports) else "warn",
            "weight": 10,
        },
        {
            "id": "synth_clean",
            "label": "Zero Static Lint Findings",
            "status": "pass" if len(lint_notes) == 0 else "warn",
            "weight": 10,
        },
    ]

    earned = 0
    possible = 0
    for chk in checks:
        w = int(chk["weight"])
        if chk["status"] == "skip":
            continue
        possible += w
        if chk["status"] == "pass":
            earned += w
        elif chk["status"] == "warn":
            earned += w // 2

    score = round((earned / possible) * 100) if possible else 0
    grade = "A+" if score >= 95 else "A" if score >= 85 else "B" if score >= 70 else "C"
    return {"score": score, "grade": grade, "checks": checks}


def extract_rtl_summary(rtl: str) -> dict[str, Any]:
    """Extract top-level module metadata (name, ports, parameters, submodules, LOC) from RTL."""
    cleaned = _strip_comments(rtl)
    mod_match = re.search(r"\bmodule\s+([A-Za-z_][A-Za-z0-9_$]*)\b", cleaned)
    top_module = mod_match.group(1) if mod_match else ""
    return {
        "top_module": top_module,
        "ports": _extract_ports(rtl) if rtl.strip() else [],
        "parameters": _extract_parameters(rtl) if rtl.strip() else [],
        "submodules": _extract_submodules(rtl, top_module) if top_module else [],
        "lines": len(rtl.splitlines()) if rtl.strip() else 0,
    }


def generate_port_instantiation(module_name: str, rtl: str | None = None) -> str:
    """Generate a Verilog-2001 named-port instantiation template for a repository IP."""
    source = rtl
    if source is None:
        for mod in scan_repo():
            if mod["module"] == module_name:
                source = mod["code"]
                break
    if not source:
        raise ValueError(f"Module '{module_name}' not found in {config.REPO_DIR}")

    summary = extract_rtl_summary(source)
    mod_id = summary["top_module"] or module_name
    params = summary["parameters"]
    ports = summary["ports"]

    lines: list[str] = []
    if params:
        lines.append(f"{mod_id} #(")
        for idx, p in enumerate(params):
            comma = "," if idx < len(params) - 1 else ""
            lines.append(f"    .{p}({p}){comma}")
        lines.append(f") u_{mod_id} (")
    else:
        lines.append(f"{mod_id} u_{mod_id} (")

    for idx, port in enumerate(ports):
        comma = "," if idx < len(ports) - 1 else ""
        lines.append(f"    .{port}({port}){comma}")
    lines.append(");")
    return "\n".join(lines)


def verilator_lint(rtl: str) -> dict[str, Any]:
    """Run `verilator --lint-only -Wall` on RTL if Verilator is installed."""
    verilator_bin = shutil.which("verilator")
    if not verilator_bin:
        return {
            "status": "skipped",
            "passed": None,
            "message": "Verilator is not installed; lint check skipped.",
            "output": "",
        }
    if not rtl.strip():
        return {
            "status": "failed",
            "passed": False,
            "message": "Generated RTL is empty.",
            "output": "",
        }

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp_path = Path(tmpdir)
        summary = extract_rtl_summary(rtl)
        fname = f"{summary['top_module'] or 'design'}.v"
        rtl_file = tmp_path / fname
        rtl_file.write_text(_ensure_trailing_newline(rtl), encoding="utf-8")
        cmd = [
            verilator_bin,
            "--lint-only",
            "-Wall",
            "-Wno-DECLFILENAME",
            "--language",
            "1364-2001",
        ]
        if Path(config.REPO_DIR).is_dir():
            cmd.extend(["-y", str(config.REPO_DIR)])
        cmd.append(str(rtl_file))
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        combined = (proc.stdout + "\n" + proc.stderr).strip()
        if proc.returncode == 0:
            return {
                "status": "passed",
                "passed": True,
                "message": "Verilator --lint-only -Wall passed.",
                "output": combined,
            }
        return {
            "status": "failed",
            "passed": False,
            "message": f"Verilator lint reported warnings/errors (exit code {proc.returncode}).",
            "output": combined,
        }


def _parse_yosys_stats(output: str) -> dict[str, Any]:
    """Parse cell, flip-flop, wire counts, and cell-type breakdown from Yosys `stat` output."""
    cells_m = re.search(r"Number of cells:\s+(\d+)", output)
    wires_m = re.search(r"Number of wires:\s+(\d+)", output)
    wire_bits_m = re.search(r"Number of wire bits:\s+(\d+)", output)
    dff_count = sum(
        int(m.group(1))
        for m in re.finditer(r"^\s*\$_?(?:DFF|SDFF|ADFF|DFFE|DLATCH)[^\s]*\s+(\d+)\s*$", output, re.MULTILINE)
    )
    cell_breakdown: dict[str, int] = {}
    for m in re.finditer(r"^\s*(\$[^\s]+)\s+(\d+)\s*$", output, re.MULTILINE):
        cell_breakdown[m.group(1)] = cell_breakdown.get(m.group(1), 0) + int(m.group(2))
    cells = int(cells_m.group(1)) if cells_m else 0
    return {
        "cells": cells,
        "flip_flops": dff_count,
        "comb_cells": max(0, cells - dff_count),
        "wires": int(wires_m.group(1)) if wires_m else 0,
        "wire_bits": int(wire_bits_m.group(1)) if wire_bits_m else 0,
        "cell_breakdown": cell_breakdown,
    }


def yosys_synth_check(rtl: str) -> dict[str, Any]:
    """Run a quick Yosys synthesis-readiness check (`proc; check; stat`) if Yosys is installed."""
    yosys_bin = shutil.which("yosys")
    if not yosys_bin:
        return {
            "status": "skipped",
            "passed": None,
            "message": "Yosys is not installed; synthesis check skipped.",
            "output": "",
            "stats": {},
        }
    if not rtl.strip():
        return {
            "status": "failed",
            "passed": False,
            "message": "Generated RTL is empty.",
            "output": "",
            "stats": {},
        }

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp_path = Path(tmpdir)
        summary = extract_rtl_summary(rtl)
        top_mod = summary["top_module"]
        rtl_file = tmp_path / f"{top_mod or 'design'}.v"
        rtl_file.write_text(_ensure_trailing_newline(rtl), encoding="utf-8")
        repo_cmds: list[str] = []
        if Path(config.REPO_DIR).is_dir():
            for v_path in sorted(Path(config.REPO_DIR).glob("*.v")):
                if v_path.stem != top_mod:
                    repo_cmds.append(f"read_verilog -I{config.REPO_DIR} {v_path}")
        stat_file = tmp_path / "stat.txt"
        top_opt = f"-top {top_mod}" if top_mod else "-auto-top"
        script_parts = [
            *repo_cmds,
            f"read_verilog -I{config.REPO_DIR} {rtl_file}",
            f"hierarchy {top_opt}",
            "proc",
            "opt_clean",
            "check -assert",
            f"tee -q -o {stat_file} stat",
        ]
        script = "; ".join(script_parts)
        proc = subprocess.run([yosys_bin, "-q", "-p", script], capture_output=True, text=True, check=False)
        stat_text = stat_file.read_text(encoding="utf-8") if stat_file.is_file() else ""
        combined = (proc.stdout + "\n" + proc.stderr + "\n" + stat_text).strip()
        if proc.returncode == 0:
            stats = _parse_yosys_stats(stat_text or combined)
            return {
                "status": "passed",
                "passed": True,
                "message": (
                    f"Yosys synthesis passed ({stats['cells']} cells, "
                    f"{stats['flip_flops']} FFs, {stats['wires']} wires)."
                ),
                "output": combined,
                "stats": stats,
            }
        return {
            "status": "failed",
            "passed": False,
            "message": f"Yosys synthesis check failed (exit code {proc.returncode}).",
            "output": combined,
            "stats": {},
        }


def syntax_check(rtl: str, tb: str) -> dict[str, Any]:
    """Compile RTL and optional testbench with `iverilog -g2001`."""
    iverilog_bin = shutil.which("iverilog")
    if not iverilog_bin:
        return {
            "status": "skipped",
            "passed": None,
            "message": "Icarus Verilog (`iverilog`) is not installed; syntax check skipped.",
            "output": "",
        }
    if not rtl.strip():
        return {
            "status": "failed",
            "passed": False,
            "message": "Generated RTL is empty.",
            "output": "No RTL code was produced.",
        }

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp_path = Path(tmpdir)
        rtl_file = tmp_path / "design.v"
        rtl_file.write_text(_ensure_trailing_newline(rtl), encoding="utf-8")
        files_to_compile = [str(rtl_file)]

        if tb.strip():
            tb_file = tmp_path / "design_tb.v"
            tb_file.write_text(_ensure_trailing_newline(tb), encoding="utf-8")
            files_to_compile.append(str(tb_file))

        out_vvp = tmp_path / "sim.vvp"
        cmd = [iverilog_bin, "-g2001", "-Wall", "-o", str(out_vvp)]
        if Path(config.REPO_DIR).is_dir():
            cmd.extend(["-y", str(config.REPO_DIR)])
        cmd.extend(files_to_compile)

        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        combined = (proc.stdout + "\n" + proc.stderr).strip()
        if proc.returncode == 0:
            return {
                "status": "passed",
                "passed": True,
                "message": "iverilog -g2001 compilation passed.",
                "output": combined,
            }
        return {
            "status": "failed",
            "passed": False,
            "message": f"iverilog -g2001 compilation failed (exit code {proc.returncode}).",
            "output": combined,
        }


def parse_vcd_summary(vcd_text: str) -> dict[str, Any]:
    """Parse signal declarations and transition counts from a VCD waveform file."""
    signals: dict[str, str] = {}
    transitions: dict[str, int] = {}
    max_time = 0
    for line in vcd_text.splitlines():
        stripped = line.strip()
        if stripped.startswith("$var"):
            parts = stripped.split()
            if len(parts) >= 5:
                code = parts[3]
                name = parts[4]
                signals.setdefault(code, name)
                transitions.setdefault(name, 0)
        elif stripped.startswith("#"):
            try:
                max_time = max(max_time, int(stripped[1:]))
            except ValueError:
                pass
        elif stripped and not stripped.startswith("$"):
            if stripped[0] in {"0", "1", "x", "z", "X", "Z"}:
                code = stripped[1:]
            elif stripped[0] in {"b", "B", "r", "R"}:
                parts = stripped.split()
                code = parts[1] if len(parts) >= 2 else ""
            else:
                code = ""
            if code in signals:
                name = signals[code]
                transitions[name] = transitions.get(name, 0) + 1
    return {
        "signal_count": len(signals),
        "max_time": max_time,
        "transitions": transitions,
    }


def parse_vcd_waves(
    vcd_text: str,
    max_signals: int = 14,
    max_events: int = 240,
) -> dict[str, Any]:
    """Parse VCD value-change events into a compact JSON structure for SVG waveform rendering."""
    if not vcd_text.strip():
        return {"max_time": 0, "signals": []}

    code_to_meta: dict[str, dict[str, Any]] = {}
    events_by_name: dict[str, list[list[Any]]] = {}
    cur_time = 0
    max_time = 0

    for line in vcd_text.splitlines():
        stripped = line.strip()
        if not stripped:
            continue
        if stripped.startswith("$var"):
            parts = stripped.split()
            if len(parts) >= 5:
                try:
                    width = int(parts[2])
                except ValueError:
                    width = 1
                code = parts[3]
                name = parts[4]
                if code not in code_to_meta:
                    code_to_meta[code] = {"name": name, "width": width}
                    events_by_name.setdefault(name, [])
        elif stripped.startswith("#"):
            try:
                cur_time = int(stripped[1:])
                max_time = max(max_time, cur_time)
            except ValueError:
                pass
        elif not stripped.startswith("$"):
            val = ""
            code = ""
            if stripped[0] in {"0", "1", "x", "z", "X", "Z"}:
                val = stripped[0].lower()
                code = stripped[1:]
            elif stripped[0] in {"b", "B"}:
                parts = stripped.split()
                if len(parts) >= 2:
                    raw_bin = parts[0][1:]
                    try:
                        val = f"0x{int(raw_bin, 2):X}"
                    except ValueError:
                        val = raw_bin
                    code = parts[1]
            if code in code_to_meta:
                name = code_to_meta[code]["name"]
                ev = events_by_name[name]
                if len(ev) < max_events:
                    if ev and ev[-1][0] == cur_time:
                        ev[-1][1] = val
                    else:
                        ev.append([cur_time, val])

    ordered = sorted(
        code_to_meta.values(),
        key=lambda m: (-len(events_by_name.get(m["name"], [])), m["name"]),
    )
    seen_names: set[str] = set()
    signals: list[dict[str, Any]] = []
    for meta in ordered:
        name = meta["name"]
        if name in seen_names:
            continue
        seen_names.add(name)
        signals.append(
            {
                "name": name,
                "width": meta["width"],
                "events": events_by_name.get(name, []),
            }
        )
        if len(signals) >= max_signals:
            break

    return {"max_time": max_time, "signals": signals}


def _inject_vcd_dump(tb: str, vcd_path: Path) -> str:
    """Inject `$dumpfile`/`$dumpvars` into a testbench if not already present."""
    if "$dumpfile" in tb:
        return tb
    tb_mod_match = re.search(r"\bmodule\s+([A-Za-z_][A-Za-z0-9_$]*)\b[^;]*;", tb)
    if not tb_mod_match:
        return tb
    hook = (
        f'\n    initial begin\n        $dumpfile("{vcd_path.as_posix()}");\n'
        f"        $dumpvars(0, {tb_mod_match.group(1)});\n    end\n"
    )
    return tb[: tb_mod_match.end()] + hook + tb[tb_mod_match.end() :]


def simulate_rtl(rtl: str, tb: str, timeout_sec: int = 10, dump_vcd: bool = False) -> dict[str, Any]:
    """Compile RTL + testbench with `iverilog -g2001` and run `vvp` simulation."""
    iverilog_bin = shutil.which("iverilog")
    vvp_bin = shutil.which("vvp")
    if not iverilog_bin or not vvp_bin:
        return {
            "status": "skipped",
            "passed": None,
            "message": "Icarus Verilog (`iverilog`/`vvp`) is not installed; simulation skipped.",
            "output": "",
        }
    if not rtl.strip() or not tb.strip():
        return {
            "status": "skipped",
            "passed": None,
            "message": "Both RTL and testbench are required for simulation; skipped.",
            "output": "",
        }

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp_path = Path(tmpdir)
        rtl_file = tmp_path / "design.v"
        tb_file = tmp_path / "design_tb.v"
        out_vvp = tmp_path / "sim.vvp"
        vcd_file = tmp_path / "wave.vcd"
        tb_to_write = _inject_vcd_dump(tb, vcd_file) if dump_vcd else tb
        rtl_file.write_text(_ensure_trailing_newline(rtl), encoding="utf-8")
        tb_file.write_text(_ensure_trailing_newline(tb_to_write), encoding="utf-8")

        compile_cmd = [iverilog_bin, "-g2001", "-Wall", "-o", str(out_vvp)]
        if Path(config.REPO_DIR).is_dir():
            compile_cmd.extend(["-y", str(config.REPO_DIR)])
        compile_cmd.extend([str(rtl_file), str(tb_file)])

        cproc = subprocess.run(compile_cmd, capture_output=True, text=True, check=False)
        if cproc.returncode != 0:
            return {
                "status": "failed",
                "passed": False,
                "message": "Simulation skipped because compilation failed.",
                "output": (cproc.stdout + "\n" + cproc.stderr).strip(),
            }

        try:
            sproc = subprocess.run(
                [vvp_bin, str(out_vvp)],
                cwd=str(tmp_path),
                capture_output=True,
                text=True,
                timeout=timeout_sec,
                check=False,
            )
        except subprocess.TimeoutExpired:
            return {
                "status": "timeout",
                "passed": False,
                "message": f"Simulation timed out after {timeout_sec}s (possible missing $finish).",
                "output": "",
            }

        sim_out = (sproc.stdout + "\n" + sproc.stderr).strip()
        has_fail = bool(re.search(r"\b(FAIL|ERROR|FATAL)\b", sim_out))
        vcd_data = ""
        vcd_summary: dict[str, Any] = {}
        if dump_vcd and vcd_file.is_file():
            vcd_data = vcd_file.read_text(encoding="utf-8", errors="replace")
            vcd_summary = parse_vcd_summary(vcd_data)
        if sproc.returncode == 0 and not has_fail:
            return {
                "status": "passed",
                "passed": True,
                "message": "vvp simulation completed with no reported failures.",
                "output": sim_out,
                "vcd_data": vcd_data,
                "vcd_summary": vcd_summary,
            }
        return {
            "status": "failed",
            "passed": False,
            "message": "vvp simulation reported failures or non-zero exit.",
            "output": sim_out,
            "vcd_data": vcd_data,
            "vcd_summary": vcd_summary,
        }


def _call_local_llm(prompt: str, temperature: float = config.TEMPERATURE) -> str:
    """Call the local Ollama chat endpoint only."""
    if ollama is None:
        raise RuntimeError("Python package `ollama` is not installed. Run: pip install -r requirements.txt")

    client = ollama.Client(host=config.OLLAMA_HOST)
    try:
        response = client.chat(
            model=config.LLM_MODEL,
            messages=[
                {
                    "role": "system",
                    "content": (
                        "You are a senior RTL engineer. Write clean, synthesizable "
                        "Verilog-2001 only (no SystemVerilog keywords such as logic, "
                        "always_ff, enum, typedef, or $clog2)."
                    ),
                },
                {"role": "user", "content": prompt},
            ],
            options={"temperature": temperature},
        )
    except Exception as exc:
        msg = str(exc)
        lowered = msg.lower()
        if "connection" in lowered or "refused" in lowered or "failed to connect" in lowered:
            raise RuntimeError(
                f"Cannot reach local Ollama server at {config.OLLAMA_HOST}. "
                "Start Ollama locally (e.g., `ollama serve`) and try again."
            ) from exc
        if "not found" in lowered or "pull" in lowered:
            raise RuntimeError(
                f"LLM model '{config.LLM_MODEL}' is not installed in Ollama. "
                "Run `ollama list` to check installed tags and set RTL_LLM_MODEL."
            ) from exc
        raise RuntimeError(f"Local Ollama chat call failed: {msg}") from exc

    if isinstance(response, dict):
        return str((response.get("message") or {}).get("content", ""))
    message = getattr(response, "message", None)
    return str(getattr(message, "content", ""))


def _parse_rtl_and_tb(raw_text: str) -> tuple[str, str, list[str]]:
    """Extract RTL and testbench using delimiters, falling back to code fences."""
    warnings: list[str] = []
    rtl_match = re.search(r"===RTL_START===\s*(.*?)\s*===RTL_END===", raw_text, re.DOTALL)
    tb_match = re.search(r"===TB_START===\s*(.*?)\s*===TB_END===", raw_text, re.DOTALL)

    if rtl_match:
        rtl = rtl_match.group(1).strip()
        tb = tb_match.group(1).strip() if tb_match else ""
        if not tb_match:
            warnings.append("Missing ===TB_START===/===TB_END=== markers; testbench may be empty.")
        return rtl, tb, warnings

    warnings.append("Model output omitted ===RTL_START===/===RTL_END=== markers; fell back to fenced code blocks.")
    blocks = re.findall(r"```(?:verilog|systemverilog|v)?\s*(.*?)```", raw_text, re.DOTALL | re.IGNORECASE)
    rtl = blocks[0].strip() if len(blocks) >= 1 else raw_text.strip()
    tb = blocks[1].strip() if len(blocks) >= 2 else ""
    return rtl, tb, warnings


def _build_prompt(
    spec_text: str,
    use_rag: bool,
    catalog: list[dict[str, str]],
    retrieved: list[dict[str, Any]],
) -> str:
    """Construct the prompt with or without retrieved repository context."""
    format_instructions = (
        "Requirements:\n"
        "- Pure Verilog-2001 only (must compile with `iverilog -g2001`).\n"
        "- Active-low asynchronous reset named `i_rst_n`, `i_`/`o_` port prefixes, "
        "`_q`/`_d` registers, `ST_` FSM localparams, and named port connections.\n"
        "- Include a self-checking testbench that prints `PASS` or `FAIL` and calls `$finish`.\n"
        "- Return ONLY the RTL and testbench wrapped in exact delimiters:\n"
        "===RTL_START===\n<rtl code>\n===RTL_END===\n"
        "===TB_START===\n<testbench code>\n===TB_END===\n"
    )

    if not use_rag:
        return f"Draft Verilog-2001 RTL and testbench for this specification.\n\n{format_instructions}\nSPECIFICATION:\n{spec_text}"

    catalog_lines = [
        f"- {item['module']} (file: {item['file']}, params: {item.get('parameters', '') or 'none'}, ports: {item['ports']})"
        for item in catalog
    ]
    catalog_block = "\n".join(catalog_lines) if catalog_lines else "(No indexed modules found)"

    snippet_blocks = []
    for item in retrieved:
        snippet_blocks.append(
            f"### Module: {item['module']} | File: {item['file']} | Score: {item['score']}\n"
            f"Parameters: {item.get('parameters', '') or 'none'}\n"
            f"Ports: {item['ports']}\n```verilog\n{item['code']}\n```"
        )
    snippets_text = "\n\n".join(snippet_blocks) if snippet_blocks else "(No matching repository modules retrieved)"

    return (
        "Draft Verilog-2001 RTL and a testbench for the specification below.\n"
        "If existing indexed modules match the specification, reuse them with their EXACT "
        "module, parameter, and port names. Never claim a missing module was retrieved.\n\n"
        f"{format_instructions}\n"
        f"INDEXED MODULE CATALOG:\n{catalog_block}\n\n"
        f"RETRIEVED REPOSITORY SNIPPETS:\n{snippets_text}\n\n"
        f"SPECIFICATION:\n{spec_text}"
    )


def build_markdown_report(title: str, result: dict[str, Any]) -> str:
    """Build a complete Markdown verification & generation report."""
    syntax_rep = result.get("syntax_report", {})
    sim_rep = result.get("sim_report", {})
    verilator_rep = result.get("verilator_report", {})
    yosys_rep = result.get("yosys_report", {})
    lint_items = result.get("lint_findings", [])
    retrieved = result.get("retrieved", [])
    warnings = result.get("warnings", [])

    md_lines = [
        f"# RTL-Assistant Draft Report ({title})",
        "",
        f"> **Disclaimer:** {DRAFT_WARNING}",
        "",
        "## Retrieved Modules",
    ]
    if retrieved:
        for r in retrieved:
            md_lines.append(f"- `{r['module']}` (`{r['file']}`, score `{r['score']}`)")
    else:
        md_lines.append("- None")

    md_lines.extend(
        [
            "",
            "## Syntax Check (`iverilog -g2001`)",
            f"- **Status:** `{syntax_rep.get('status', 'unknown')}`",
            f"- **Message:** {syntax_rep.get('message', '')}",
            "",
            "## Simulation Check (`vvp`)",
            f"- **Status:** `{sim_rep.get('status', 'skipped')}`",
            f"- **Message:** {sim_rep.get('message', '')}",
            "",
            "## Verilator Lint (`verilator --lint-only -Wall`)",
            f"- **Status:** `{verilator_rep.get('status', 'skipped')}`",
            f"- **Message:** {verilator_rep.get('message', '')}",
            "",
            "## Yosys Synthesis Check",
            f"- **Status:** `{yosys_rep.get('status', 'skipped')}`",
            f"- **Message:** {yosys_rep.get('message', '')}",
            "",
            "## Static Lint Notes",
            *(f"- {note}" for note in (lint_items or ["None"])),
            "",
            "## Warnings",
            *(f"- {w}" for w in (warnings or ["None"])),
            "",
            "## Generated RTL",
            "```verilog",
            result.get("rtl", ""),
            "```",
            "",
            "## Generated Testbench",
            "```verilog",
            result.get("testbench", ""),
            "```",
        ]
    )
    return "\n".join(md_lines)


def save_outputs(prefix: str, result: dict[str, Any], output_dir: Path = config.OUTPUT_DIR) -> dict[str, Path]:
    """Save generated RTL, testbench, and summary report to `output_dir`."""
    out_path = Path(output_dir)
    out_path.mkdir(parents=True, exist_ok=True)
    safe_prefix = re.sub(r"[^A-Za-z0-9_-]+", "_", prefix).strip("_") or "draft"
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    base = f"{safe_prefix}_{stamp}"

    rtl_path = out_path / f"{base}.v"
    tb_path = out_path / f"{base}_tb.v"
    md_path = out_path / f"{base}_report.md"

    rtl_path.write_text(result.get("rtl", ""), encoding="utf-8")
    tb_path.write_text(result.get("testbench", ""), encoding="utf-8")
    md_path.write_text(build_markdown_report(base, result), encoding="utf-8")
    return {"rtl": rtl_path, "tb": tb_path, "report": md_path}


def generate_rtl(
    spec_text: str,
    use_rag: bool = True,
    top_k: int = config.TOP_K,
    temperature: float = config.TEMPERATURE,
    run_sim: bool = False,
    progress_cb: Callable[[str], None] | None = None,
) -> dict[str, Any]:
    """Generate draft Verilog-2001 RTL + testbench and run up to 2 syntax repairs."""
    warnings: list[str] = [DRAFT_WARNING]
    if not spec_text.strip():
        raise ValueError("Specification text is empty. Please provide a specification.")

    def _notify(msg: str) -> None:
        if progress_cb is not None:
            progress_cb(msg)

    retrieved: list[dict[str, Any]] = []
    catalog: list[dict[str, str]] = []
    if use_rag:
        _notify("Retrieving matching IP modules from local ChromaDB...")
        collection = _get_collection()
        catalog = _get_indexed_catalog(collection)
        retrieved = retrieve(spec_text, top_k=top_k)
        if not retrieved:
            warnings.append("No matching modules were retrieved from the local index.")

    _notify("Drafting Verilog-2001 RTL & testbench via local Ollama...")
    prompt = _build_prompt(spec_text, use_rag, catalog, retrieved)
    raw_output = _call_local_llm(prompt, temperature=temperature)
    rtl, tb, parse_warnings = _parse_rtl_and_tb(raw_output)
    warnings.extend(parse_warnings)

    _notify("Running `iverilog -g2001` syntax check...")
    report = syntax_check(rtl, tb)

    # At most two repair attempts if compilation fails.
    attempts = 0
    while report["status"] == "failed" and attempts < 2:
        attempts += 1
        _notify(f"Repairing syntax error (attempt {attempts}/2)...")
        repair_prompt = (
            f"Your previous Verilog-2001 output failed `iverilog -g2001` compilation.\n"
            f"Compiler error:\n{report['output']}\n\n"
            "Fix the RTL and testbench and return them using the exact delimiters "
            "===RTL_START===, ===RTL_END===, ===TB_START===, ===TB_END===.\n\n"
            f"Original specification:\n{spec_text}\n\n"
            f"Previous RTL:\n{rtl}\n\nPrevious Testbench:\n{tb}"
        )
        raw_output = _call_local_llm(repair_prompt, temperature=temperature)
        rtl, tb, repair_parse_warnings = _parse_rtl_and_tb(raw_output)
        warnings.extend(repair_parse_warnings)
        report = syntax_check(rtl, tb)

    if attempts > 0:
        warnings.append(f"Performed {attempts} automated syntax-repair attempt(s); final status: {report['status']}.")

    lint_findings = lint_rtl(rtl)
    rtl_summary = extract_rtl_summary(rtl)
    verilator_report: dict[str, Any] = {
        "status": "skipped",
        "passed": None,
        "message": "Skipped because iverilog syntax check did not pass.",
        "output": "",
    }
    yosys_report: dict[str, Any] = {
        "status": "skipped",
        "passed": None,
        "message": "Skipped because iverilog syntax check did not pass.",
        "output": "",
    }
    sim_report: dict[str, Any] = {
        "status": "skipped",
        "passed": None,
        "message": "Simulation not requested.",
        "output": "",
    }
    if report["status"] == "passed":
        if run_sim:
            _notify("Running `vvp` simulation...")
            sim_report = simulate_rtl(rtl, tb, dump_vcd=True)
            if sim_report["status"] == "failed":
                _notify("Simulation failed; attempting 1 simulation-feedback repair...")
                sim_repair_prompt = (
                    "Your Verilog-2001 RTL and testbench compiled, but `vvp` simulation failed.\n"
                    f"Simulation output:\n{sim_report['output']}\n\n"
                    "Fix the RTL or testbench bug and return them using the exact delimiters "
                    "===RTL_START===, ===RTL_END===, ===TB_START===, ===TB_END===.\n\n"
                    f"Original specification:\n{spec_text}\n\n"
                    f"Previous RTL:\n{rtl}\n\nPrevious Testbench:\n{tb}"
                )
                raw_sim_fix = _call_local_llm(sim_repair_prompt, temperature=temperature)
                rtl_fix, tb_fix, sim_parse_warnings = _parse_rtl_and_tb(raw_sim_fix)
                warnings.extend(sim_parse_warnings)
                fix_syntax = syntax_check(rtl_fix, tb_fix)
                if fix_syntax["status"] == "passed":
                    rtl, tb, report = rtl_fix, tb_fix, fix_syntax
                    sim_report = simulate_rtl(rtl, tb, dump_vcd=True)
                    lint_findings = lint_rtl(rtl)
                    rtl_summary = extract_rtl_summary(rtl)
                warnings.append(f"Performed 1 simulation-feedback repair attempt; final sim status: {sim_report['status']}.")

        _notify("Running Verilator & Yosys checks (if installed)...")
        verilator_report = verilator_lint(rtl)
        yosys_report = yosys_synth_check(rtl)

    return {
        "rtl": rtl,
        "testbench": tb,
        "retrieved": retrieved,
        "prompt_used": prompt,
        "syntax_report": report,
        "sim_report": sim_report,
        "verilator_report": verilator_report,
        "yosys_report": yosys_report,
        "rtl_summary": rtl_summary,
        "lint_findings": lint_findings,
        "warnings": warnings,
    }
