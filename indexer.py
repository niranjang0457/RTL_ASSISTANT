"""Local Verilog/SystemVerilog repository indexer using Ollama + ChromaDB."""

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


_MODULE_BLOCK_RE = re.compile(
    r"\bmodule\s+([A-Za-z_][A-Za-z0-9_$]*)\b.*?\bendmodule\b",
    re.DOTALL,
)
_PORT_DECL_RE = re.compile(
    r"\b(?:input|output|inout)\b[^;,\)]*?\b([A-Za-z_][A-Za-z0-9_$]*)\s*(?=[,\)\n;]|$)",
    re.MULTILINE,
)
_INSTANCE_RE = re.compile(
    r"^\s*([A-Za-z_][A-Za-z0-9_$]*)\s*(?:#\s*\([^;]*?\)\s*)?([A-Za-z_][A-Za-z0-9_$]*)\s*\(",
    re.MULTILINE | re.DOTALL,
)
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
    "begin",
    "end",
    "function",
    "endfunction",
    "generate",
    "endgenerate",
}


def _extract_ports(module_code: str) -> list[str]:
    """Extract port names from a Verilog module header/body."""
    ports: list[str] = []
    seen: set[str] = set()
    for match in _PORT_DECL_RE.finditer(module_code):
        name = match.group(1)
        if name not in seen and name not in _VERILOG_KEYWORDS:
            seen.add(name)
            ports.append(name)
    return ports


def _extract_submodules(module_code: str, own_name: str) -> list[str]:
    """Extract instantiated submodule names from a Verilog module."""
    subs: list[str] = []
    seen: set[str] = set()
    for match in _INSTANCE_RE.finditer(module_code):
        mod_type = match.group(1)
        if mod_type != own_name and mod_type not in _VERILOG_KEYWORDS and mod_type not in seen:
            seen.add(mod_type)
            subs.append(mod_type)
    return subs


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


def build_index(repo_dir: Path = config.REPO_DIR, db_dir: Path = config.DB_DIR) -> dict[str, int]:
    """Index `.v` and `.sv` files in `repo_dir` into a local ChromaDB collection."""
    if chromadb is None:
        raise RuntimeError(f"chromadb is not installed ({_CHROMA_IMPORT_ERROR}). Run: pip install -r requirements.txt")
    if ollama is None:
        raise RuntimeError(f"ollama is not installed ({_OLLAMA_IMPORT_ERROR}). Run: pip install -r requirements.txt")

    repo_path = Path(repo_dir)
    db_path = Path(db_dir)
    if not repo_path.exists() or not repo_path.is_dir():
        raise FileNotFoundError(f"Repository directory not found: {repo_path}")

    rtl_files = sorted(
        p for p in repo_path.rglob("*") if p.is_file() and p.suffix.lower() in {".v", ".sv"}
    )
    if not rtl_files:
        raise FileNotFoundError(f"No .v or .sv files found under {repo_path}")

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
                        "submodules": ", ".join(submodules),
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


if __name__ == "__main__":
    try:
        stats = build_index()
        print(f"Indexed {stats['files']} files, {stats['modules']} modules, {stats['chunks']} chunks.")
    except Exception as err:
        print(f"Indexing failed: {err}")
        raise SystemExit(1)
