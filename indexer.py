"""Local Verilog/SystemVerilog repository indexer using Ollama + ChromaDB."""

import argparse
from pathlib import Path
import re
from typing import Any

import config  # noqa: F401 - ensures telemetry/offline env vars are set first

try:
    import chromadb
    from chromadb.config import Settings
except ImportError as exc:  # pragma: no cover
    chromadb = None  # type: ignore[assignment]
    Settings = None  # type: ignore[assignment]
    _CHROMA_IMPORT_ERROR = exc
else:
    _CHROMA_IMPORT_ERROR = None

try:
    import ollama
except ImportError as exc:  # pragma: no cover
    ollama = None  # type: ignore[assignment]
    _OLLAMA_IMPORT_ERROR = exc
else:
    _OLLAMA_IMPORT_ERROR = None


_BLOCK_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)
_LINE_COMMENT_RE = re.compile(r"//.*?$", re.MULTILINE)
_MODULE_BLOCK_RE = re.compile(
    r"\bmodule\s+([A-Za-z_][A-Za-z0-9_$]*)\b.*?\bendmodule\b",
    re.DOTALL,
)
_PORT_DECL_RE = re.compile(
    r"\b(?:input|output|inout)\b[^;,\)]*?\b([A-Za-z_][A-Za-z0-9_$]*)\s*(?=[,\)\n;]|$)",
    re.MULTILINE,
)
_PARAM_DECL_RE = re.compile(
    r"\bparameter\b(?:\s+(?:integer|real|realtime|time|signed|\[[^\]]+\]))*\s+([A-Za-z_][A-Za-z0-9_$]*)\s*=",
    re.MULTILINE,
)
_INSTANCE_RE = re.compile(
    r"^\s*([A-Za-z_][A-Za-z0-9_$]*)\s*(?:#\s*\([^;]*?\)\s*)?([A-Za-z_][A-Za-z0-9_$]*)\s*\(",
    re.MULTILINE | re.DOTALL,
)
_DESC_LINE_RE = re.compile(r"^\s*//\s*Description\s*:\s*(.+)$", re.MULTILINE | re.IGNORECASE)

_VERILOG_KEYWORDS = {
    "module",
    "endmodule",
    "input",
    "output",
    "inout",
    "wire",
    "reg",
    "logic",
    "integer",
    "localparam",
    "parameter",
    "always",
    "assign",
    "if",
    "else",
    "case",
    "endcase",
    "for",
    "while",
    "repeat",
    "begin",
    "end",
    "function",
    "endfunction",
    "task",
    "endtask",
    "generate",
    "endgenerate",
    "initial",
}


def _strip_comments(code: str) -> str:
    """Remove `/* ... */` and `// ...` comments from Verilog source."""
    without_block = _BLOCK_COMMENT_RE.sub("", code)
    return _LINE_COMMENT_RE.sub("", without_block)


def _extract_ports(module_code: str) -> list[str]:
    """Extract port names from a Verilog module header/body."""
    cleaned = _strip_comments(module_code)
    ports: list[str] = []
    seen: set[str] = set()
    for match in _PORT_DECL_RE.finditer(cleaned):
        name = match.group(1)
        if name not in seen and name not in _VERILOG_KEYWORDS:
            seen.add(name)
            ports.append(name)
    return ports


def _extract_parameters(module_code: str) -> list[str]:
    """Extract parameter names from a Verilog module."""
    cleaned = _strip_comments(module_code)
    params: list[str] = []
    seen: set[str] = set()
    for match in _PARAM_DECL_RE.finditer(cleaned):
        name = match.group(1)
        if name not in seen and name not in _VERILOG_KEYWORDS:
            seen.add(name)
            params.append(name)
    return params


def _extract_submodules(module_code: str, own_name: str) -> list[str]:
    """Extract instantiated submodule names from a Verilog module."""
    cleaned = _strip_comments(module_code)
    subs: list[str] = []
    seen: set[str] = set()
    for match in _INSTANCE_RE.finditer(cleaned):
        mod_type = match.group(1)
        if mod_type != own_name and mod_type not in _VERILOG_KEYWORDS and mod_type not in seen:
            seen.add(mod_type)
            subs.append(mod_type)
    return subs


def _extract_description(source: str) -> str:
    """Extract an optional multi-line `// Description: ...` header summary."""
    lines = source.splitlines()
    for idx, line in enumerate(lines):
        match = _DESC_LINE_RE.match(line)
        if match:
            parts = [match.group(1).strip()]
            for next_line in lines[idx + 1 :]:
                stripped = next_line.strip()
                if not stripped.startswith("//"):
                    break
                content = stripped[2:].strip()
                if not content or set(content) <= {"=", "-", "*"}:
                    break
                parts.append(content)
            return " ".join(parts)
    return ""


def scan_repo(
    repo_dir: Path = config.REPO_DIR,
    include_tb: bool = False,
) -> list[dict[str, Any]]:
    """Scan `repo_dir` on disk and return parsed module metadata without needing Ollama."""
    repo_path = Path(repo_dir)
    if not repo_path.exists() or not repo_path.is_dir():
        return []

    rtl_files = sorted(
        p
        for p in repo_path.rglob("*")
        if p.is_file()
        and p.suffix.lower() in {".v", ".sv"}
        and (include_tb or not _is_testbench_path(p, repo_path))
    )
    tb_dir = repo_path / "tb"
    modules: list[dict[str, Any]] = []
    for file_path in rtl_files:
        rel_path = file_path.relative_to(repo_path).as_posix()
        source = file_path.read_text(encoding="utf-8", errors="replace")
        file_desc = _extract_description(source)
        matches = list(_MODULE_BLOCK_RE.finditer(source))
        blocks = [(m.group(1), m.group(0)) for m in matches] if matches else [(file_path.stem, source)]

        for mod_name, block_code in blocks:
            tb_candidate = tb_dir / f"{mod_name}_tb.v"
            modules.append(
                {
                    "module": mod_name,
                    "file": rel_path,
                    "ports": ", ".join(_extract_ports(block_code)),
                    "parameters": ", ".join(_extract_parameters(block_code)),
                    "submodules": ", ".join(_extract_submodules(block_code, mod_name)),
                    "description": file_desc,
                    "code": block_code,
                    "tb_file": tb_candidate.relative_to(repo_path).as_posix() if tb_candidate.is_file() else "",
                }
            )
    return sorted(modules, key=lambda item: item["module"])


def _is_testbench_path(file_path: Path, repo_root: Path) -> bool:
    """Return True if a file lives under a `tb/` folder or ends with `_tb.v`/`_tb.sv`."""
    rel_parts = file_path.relative_to(repo_root).parts
    if any(part.lower() in {"tb", "testbench", "testbenches", "sim"} for part in rel_parts[:-1]):
        return True
    stem_lower = file_path.stem.lower()
    return stem_lower.endswith("_tb") or stem_lower.startswith("tb_")


def _split_with_overlap(text: str, max_chars: int, overlap: int) -> list[str]:
    """Split oversized text into overlapping character chunks."""
    if len(text) <= max_chars:
        return [text]
    chunks: list[str] = []
    step = max(1, max_chars - overlap)
    start = 0
    while start < len(text):
        chunks.append(text[start : start + max_chars])
        if start + max_chars >= len(text):
            break
        start += step
    return chunks


def _extract_embedding(response: Any) -> list[float]:
    """Support both current (`embed`) and older (`embeddings`) Ollama shapes."""
    if isinstance(response, dict):
        if "embeddings" in response and response["embeddings"]:
            return list(response["embeddings"][0])
        if "embedding" in response:
            return list(response["embedding"])
    embeddings_attr = getattr(response, "embeddings", None)
    if embeddings_attr:
        return list(embeddings_attr[0])
    embedding_attr = getattr(response, "embedding", None)
    if embedding_attr:
        return list(embedding_attr)
    raise RuntimeError(f"Unexpected Ollama embedding response shape: {type(response).__name__}")


def _embed_text(client: Any, text: str) -> list[float]:
    """Request an embedding from the local Ollama server only."""
    try:
        if hasattr(client, "embed"):
            resp = client.embed(model=config.EMBED_MODEL, input=text)
        else:
            resp = client.embeddings(model=config.EMBED_MODEL, prompt=text)
        return _extract_embedding(resp)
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
                f"Embedding model '{config.EMBED_MODEL}' is not available in Ollama. "
                f"Pull it while online (`ollama pull {config.EMBED_MODEL}`) or set RTL_EMBED_MODEL."
            ) from exc
        raise RuntimeError(f"Local Ollama embedding failed: {msg}") from exc


def build_index(
    repo_dir: Path = config.REPO_DIR,
    db_dir: Path = config.DB_DIR,
    include_tb: bool = False,
) -> dict[str, int]:
    """Index `.v` and `.sv` IP modules in `repo_dir` into a local ChromaDB collection."""
    if chromadb is None:
        raise RuntimeError(f"chromadb is not installed ({_CHROMA_IMPORT_ERROR}). Run: pip install -r requirements.txt")
    if ollama is None:
        raise RuntimeError(f"ollama is not installed ({_OLLAMA_IMPORT_ERROR}). Run: pip install -r requirements.txt")

    repo_path = Path(repo_dir)
    db_path = Path(db_dir)
    if not repo_path.exists() or not repo_path.is_dir():
        raise FileNotFoundError(f"Repository directory not found: {repo_path}")

    rtl_files = sorted(
        p
        for p in repo_path.rglob("*")
        if p.is_file()
        and p.suffix.lower() in {".v", ".sv"}
        and (include_tb or not _is_testbench_path(p, repo_path))
    )
    if not rtl_files:
        raise FileNotFoundError(f"No .v or .sv IP files found under {repo_path}")

    db_path.mkdir(parents=True, exist_ok=True)
    chroma_client = chromadb.PersistentClient(
        path=str(db_path),
        settings=Settings(anonymized_telemetry=False),
    )

    # Rebuild collection idempotently for clean demo runs.
    try:
        chroma_client.delete_collection(name=config.COLLECTION_NAME)
    except Exception:
        pass

    collection = chroma_client.get_or_create_collection(
        name=config.COLLECTION_NAME,
        metadata={"hnsw:space": "cosine"},
    )
    ollama_client = ollama.Client(host=config.OLLAMA_HOST)

    ids: list[str] = []
    documents: list[str] = []
    embeddings: list[list[float]] = []
    metadatas: list[dict[str, str]] = []
    module_names: set[str] = set()

    for file_path in rtl_files:
        rel_path = file_path.relative_to(repo_path).as_posix()
        source = file_path.read_text(encoding="utf-8", errors="replace")
        file_desc = _extract_description(source)

        matches = list(_MODULE_BLOCK_RE.finditer(source))
        blocks: list[tuple[str, str]] = []
        if matches:
            for match in matches:
                blocks.append((match.group(1), match.group(0)))
        else:
            blocks.append((file_path.stem, source))

        for mod_idx, (mod_name, block_code) in enumerate(blocks):
            module_names.add(mod_name)
            ports = _extract_ports(block_code)
            params = _extract_parameters(block_code)
            submodules = _extract_submodules(block_code, mod_name)
            chunks = _split_with_overlap(block_code, config.MAX_CHUNK_CHARS, config.CHUNK_OVERLAP)

            for chunk_idx, chunk_text in enumerate(chunks):
                doc_id = f"{rel_path}::{mod_name}::{mod_idx}::{chunk_idx}"
                ids.append(doc_id)
                documents.append(chunk_text)
                embeddings.append(_embed_text(ollama_client, chunk_text))
                metadatas.append(
                    {
                        "file": rel_path,
                        "module": mod_name,
                        "ports": ", ".join(ports),
                        "parameters": ", ".join(params),
                        "submodules": ", ".join(submodules),
                        "description": file_desc,
                    }
                )

    collection.add(
        ids=ids,
        documents=documents,
        embeddings=embeddings,
        metadatas=metadatas,
    )

    return {
        "files": len(rtl_files),
        "modules": len(module_names),
        "chunks": len(ids),
    }


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Index local Verilog/SystemVerilog IP modules into ChromaDB.")
    parser.add_argument("--repo-dir", type=Path, default=config.REPO_DIR, help="Path to RTL repository directory.")
    parser.add_argument("--db-dir", type=Path, default=config.DB_DIR, help="Path to ChromaDB persistence directory.")
    parser.add_argument("--include-tb", action="store_true", help="Also index testbench files (*_tb.v, tb/).")
    return parser.parse_args()


if __name__ == "__main__":
    args = _parse_args()
    try:
        stats = build_index(repo_dir=args.repo_dir, db_dir=args.db_dir, include_tb=args.include_tb)
        print(f"Indexed {stats['files']} files, {stats['modules']} modules, {stats['chunks']} chunks.")
    except Exception as err:
        print(f"Indexing failed: {err}")
        raise SystemExit(1)
