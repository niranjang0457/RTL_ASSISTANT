# Local RTL-Assistant (Spec-to-RTL RAG Demo)

A beginner-friendly, local-only demonstration of spec-to-RTL drafting using **Ollama** + **ChromaDB** + **Streamlit** on synthetic Verilog-2001 examples.

> **Disclaimer:** Generated RTL is a **draft only**. It must be reviewed, simulated, and verified by an RTL engineer before use.

## Current Environment Check (at project creation)
- **Already present on this machine:** `python3` (`3.12.3`), `iverilog` (`12.0`).
- **Missing on this machine:** `ollama` (and local models), plus Python packages in `requirements.txt` (`streamlit`, `chromadb`, `pypdf`, `ollama`).

## Windows PowerShell Setup & Run Instructions

### 1. Check Installed Ollama Models
Verify that Ollama is running locally (`http://127.0.0.1:11434`) and check your exact installed tags:
```powershell
ollama list
```
- You need a local coding LLM (e.g., Qwen) and the embedding model `nomic-embed-text`.
- `nomic-embed-text` is required for RAG embeddings and may need to be downloaded **while online** before running an offline demo:
```powershell
ollama pull nomic-embed-text
```
- Set `RTL_LLM_MODEL` and `RTL_EMBED_MODEL` to the **exact tags** shown by `ollama list`:
```powershell
$env:RTL_LLM_MODEL = "qwen2.5-coder:7b"   # replace with your exact tag from `ollama list`
$env:RTL_EMBED_MODEL = "nomic-embed-text"
```

### 2. Create Virtual Environment & Install Python Dependencies
```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```
*(Optional: Install Icarus Verilog `iverilog` and add it to `PATH` to enable the automatic `iverilog -g2001` syntax check.)*

### 3. Index the Sample Repository
```powershell
python indexer.py
```

### 4. Launch the Streamlit App
```powershell
streamlit run app.py
```
Open the local URL printed by Streamlit (typically `http://localhost:8501`).
