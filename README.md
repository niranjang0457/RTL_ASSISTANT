# Local RTL-Assistant — Spec-to-RTL RAG Prototype

A local-only, privacy-first **Spec-to-RTL** prototype built with **Ollama**, **ChromaDB**, and **Streamlit** for evaluation and demonstration in restricted or government PSU engineering environments.

All demonstration files in this repository (`sample_repo/` and `specs/`) are **100% synthetic public examples** designed to show how an organization can index its own internal IP blocks locally and draft Verilog-2001 RTL without sending source code or specifications to external cloud APIs.

> **Engineering Disclaimer:** Generated RTL is a **draft only**. Automated retrieval and `iverilog -g2001` syntax checks do not prove functional correctness, timing closure, or synthesis readiness. All generated RTL must be reviewed, simulated, and verified by an RTL engineer before use.

---

## Key Prototype Capabilities
- **Local-Only Inference & Embeddings:** Configured to use only the local Ollama server (`http://127.0.0.1:11434`), with ChromaDB/Streamlit telemetry disabled. *(Note: software configuration alone does not prove a machine is physically air-gapped; physical network isolation must be verified at the system/network level.)*
- **Repository-Aware RTL Drafting (RAG):** Indexes Verilog/SystemVerilog modules (`module ... endmodule`), ports, and submodule instantiations into a persistent local ChromaDB vector store (`chroma_db/`).
- **Side-by-Side Comparison:** Compares **With Repo Knowledge (RAG)** against **Plain AI (No Repo)** on the same specification, highlighting reused IP modules and exact port names.
- **No-Match Handling:** Demonstrates via `specs/spec_no_match.txt` that when no matching IP exists in the repository, the assistant does not fabricate a repo match and still drafts a standalone module.
- **Automated Verilog-2001 Syntax Check:** Compiles drafted RTL and testbenches using `iverilog -g2001` (with up to two automated repair attempts if compilation fails) and exports `.v`, `_tb.v`, and `.md` reports.

---

## Pre-Demo Environment Checklist (Windows PowerShell)

### 1. Verify Local Ollama Models
Ensure Ollama is running locally (`http://127.0.0.1:11434`) and check the exact model tags installed:
```powershell
ollama list
```
- Confirm a local coding LLM (e.g., Qwen) and the embedding model `nomic-embed-text` are present.
- `nomic-embed-text` is required for RAG embeddings and must be pulled **while online** before an offline demonstration:
```powershell
ollama pull nomic-embed-text
```
- Set `RTL_LLM_MODEL` and `RTL_EMBED_MODEL` to the **exact tags** shown by `ollama list`:
```powershell
$env:RTL_LLM_MODEL = "qwen2.5-coder:7b"   # replace with the exact tag from `ollama list`
$env:RTL_EMBED_MODEL = "nomic-embed-text"
```

### 2. Create Virtual Environment & Install Python Dependencies
```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```
*(Optional: Install **Icarus Verilog** (`iverilog`) and add it to `PATH` to enable the automatic Verilog-2001 syntax check in the UI. If absent, the syntax check cleanly reports `skipped`.)*

### 3. Index the Sample Repository
```powershell
python indexer.py
```

### 4. Launch the Prototype UI
```powershell
streamlit run app.py
```
Open the local URL printed by Streamlit (typically `http://localhost:8501`). See [DEMO_NOTES.md](DEMO_NOTES.md) for the step-by-step demonstration script (`uart_ctrl` RAG match vs `pwm_generator` no-match).
