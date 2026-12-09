"""Configuration for the local RTL-Assistant RAG demo.

Uses only the Python standard library and derives all paths from this file's
directory. Telemetry/offline environment variables are set here before
ChromaDB or related libraries are imported. Note that setting environment
variables alone does not prove physical air-gapped isolation.
"""

import os
from pathlib import Path

# Disable ChromaDB / Hugging Face telemetry and network checks before imports.
os.environ.setdefault("ANONYMIZED_TELEMETRY", "FALSE")
os.environ.setdefault("CHROMA_TELEMETRY_IMPL", "none")
os.environ.setdefault("HF_HUB_OFFLINE", "1")
os.environ.setdefault("TRANSFORMERS_OFFLINE", "1")
os.environ.setdefault("DO_NOT_TRACK", "1")

# Project paths derived dynamically from config.py location.
ROOT_DIR: Path = Path(__file__).resolve().parent
REPO_DIR: Path = ROOT_DIR / "sample_repo"
DB_DIR: Path = ROOT_DIR / "chroma_db"
OUTPUT_DIR: Path = ROOT_DIR / "outputs"
SPECS_DIR: Path = ROOT_DIR / "specs"

# Local Ollama endpoint (never call external cloud APIs).
OLLAMA_HOST: str = os.environ.get("OLLAMA_HOST", "http://127.0.0.1:11434")

# Set RTL_LLM_MODEL to the exact Qwen tag shown by `ollama list` if your
# installed tag differs from the default below (e.g., qwen2.5-coder:7b-instruct).
LLM_MODEL: str = os.environ.get("RTL_LLM_MODEL", "qwen2.5-coder:7b")
EMBED_MODEL: str = os.environ.get("RTL_EMBED_MODEL", "nomic-embed-text")

# RAG and generation settings.
TOP_K: int = 4
MAX_CHUNK_CHARS: int = 4000
CHUNK_OVERLAP: int = 300
TEMPERATURE: float = 0.2
COLLECTION_NAME: str = "rtl_repo_demo"
