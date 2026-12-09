"""Local RAG retrieval, Verilog-2001 syntax checking, and RTL drafting agent."""

from pathlib import Path
import re
import shutil
import subprocess
import tempfile
from typing import Any

import config  # noqa: F401 - ensures telemetry/offline env vars are set first
from indexer import _embed_text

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
    """Build a compact catalog of indexed modules and their ports."""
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
                }
            )
    return sorted(catalog, key=lambda item: item["module"])


def retrieve(spec_text: str, top_k: int = config.TOP_K) -> list[dict[str, Any]]:
    """Retrieve relevant RTL modules via exact name match + local vector search."""
    if not spec_text.strip():
        return []
    collection = _get_collection()
    if collection is None:
        return []

    total_docs = collection.count()
    if total_docs == 0:
        return []

    results_by_key: dict[tuple[str, str, str], dict[str, Any]] = {}

    # 1. Exact module-name matching against the specification text.
    all_items = collection.get(include=["documents", "metadatas"])
    all_docs = all_items.get("documents") or []
    all_metas = all_items.get("metadatas") or []
    for doc, meta in zip(all_docs, all_metas):
        if not meta:
            continue
        mod_name = str(meta.get("module", ""))
        if mod_name and re.search(rf"\b{re.escape(mod_name)}\b", spec_text):
            key = (str(meta.get("file", "")), mod_name, doc)
            results_by_key[key] = {
                "file": str(meta.get("file", "")),
                "module": mod_name,
                "ports": str(meta.get("ports", "")),
                "code": doc,
                "score": 1.0,
            }

    # 2. Vector similarity search using local Ollama embeddings.
    if ollama is not None:
        ollama_client = ollama.Client(host=config.OLLAMA_HOST)
        query_emb = _embed_text(ollama_client, spec_text)
        n_results = min(max(1, top_k), total_docs)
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
            key = (file_name, mod_name, doc)
            if key not in results_by_key or sim_score > results_by_key[key]["score"]:
                results_by_key[key] = {
                    "file": file_name,
                    "module": mod_name,
                    "ports": str(meta.get("ports", "")),
                    "code": doc,
                    "score": sim_score,
                }

    ranked = sorted(results_by_key.values(), key=lambda item: item["score"], reverse=True)
    return ranked[:top_k]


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
        rtl_file.write_text(rtl, encoding="utf-8")
        files_to_compile = [str(rtl_file)]

        if tb.strip():
            tb_file = tmp_path / "design_tb.v"
            tb_file.write_text(tb, encoding="utf-8")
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


def _call_local_llm(prompt: str) -> str:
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
            options={"temperature": config.TEMPERATURE},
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
        "- Return ONLY the RTL and a self-checking Verilog-2001 testbench wrapped in exact delimiters:\n"
        "===RTL_START===\n<rtl code>\n===RTL_END===\n"
        "===TB_START===\n<testbench code>\n===TB_END===\n"
    )

    if not use_rag:
        return f"Draft Verilog-2001 RTL and testbench for this specification.\n\n{format_instructions}\nSPECIFICATION:\n{spec_text}"

    catalog_lines = [
        f"- {item['module']} (file: {item['file']}, ports: {item['ports']})"
        for item in catalog
    ]
    catalog_block = "\n".join(catalog_lines) if catalog_lines else "(No indexed modules found)"

    snippet_blocks = []
    for item in retrieved:
        snippet_blocks.append(
            f"### Module: {item['module']} | File: {item['file']} | Score: {item['score']}\n"
            f"Ports: {item['ports']}\n```verilog\n{item['code']}\n```"
        )
    snippets_text = "\n\n".join(snippet_blocks) if snippet_blocks else "(No matching repository modules retrieved)"

    return (
        "Draft Verilog-2001 RTL and a testbench for the specification below.\n"
        "If existing indexed modules match the specification, reuse them with their EXACT "
        "module and port names. Never claim a missing module was retrieved.\n\n"
        f"{format_instructions}\n"
        f"INDEXED MODULE CATALOG:\n{catalog_block}\n\n"
        f"RETRIEVED REPOSITORY SNIPPETS:\n{snippets_text}\n\n"
        f"SPECIFICATION:\n{spec_text}"
    )


def generate_rtl(spec_text: str, use_rag: bool = True) -> dict[str, Any]:
    """Generate draft Verilog-2001 RTL + testbench and run up to 2 syntax repairs."""
    warnings: list[str] = [DRAFT_WARNING]
    if not spec_text.strip():
        raise ValueError("Specification text is empty. Please provide a specification.")

    retrieved: list[dict[str, Any]] = []
    catalog: list[dict[str, str]] = []
    if use_rag:
        collection = _get_collection()
        catalog = _get_indexed_catalog(collection)
        retrieved = retrieve(spec_text, top_k=config.TOP_K)
        if not retrieved:
            warnings.append("No matching modules were retrieved from the local index.")

    prompt = _build_prompt(spec_text, use_rag, catalog, retrieved)
    raw_output = _call_local_llm(prompt)
    rtl, tb, parse_warnings = _parse_rtl_and_tb(raw_output)
    warnings.extend(parse_warnings)

    report = syntax_check(rtl, tb)

    # At most two repair attempts if compilation fails.
    attempts = 0
    while report["status"] == "failed" and attempts < 2:
        attempts += 1
        repair_prompt = (
            f"Your previous Verilog-2001 output failed `iverilog -g2001` compilation.\n"
            f"Compiler error:\n{report['output']}\n\n"
            "Fix the RTL and testbench and return them using the exact delimiters "
            "===RTL_START===, ===RTL_END===, ===TB_START===, ===TB_END===.\n\n"
            f"Original specification:\n{spec_text}\n\n"
            f"Previous RTL:\n{rtl}\n\nPrevious Testbench:\n{tb}"
        )
        raw_output = _call_local_llm(repair_prompt)
        rtl, tb, repair_parse_warnings = _parse_rtl_and_tb(raw_output)
        warnings.extend(repair_parse_warnings)
        report = syntax_check(rtl, tb)

    if attempts > 0:
        warnings.append(f"Performed {attempts} automated syntax-repair attempt(s); final status: {report['status']}.")

    return {
        "rtl": rtl,
        "testbench": tb,
        "retrieved": retrieved,
        "prompt_used": prompt,
        "syntax_report": report,
        "warnings": warnings,
    }
