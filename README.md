# Local RTL-Assistant — Spec-to-RTL RAG Prototype

A local-only, privacy-first **Spec-to-RTL** prototype built with **Ollama**, **ChromaDB**, and **Streamlit** for evaluation and demonstration in restricted or government PSU engineering environments.

All demonstration files in this repository (`sample_repo/` and `specs/`) are **100% synthetic public examples** designed to show how an organization can index its own internal IP blocks locally and draft Verilog-2001 RTL without sending source code or specifications to external cloud APIs.

> **Engineering Disclaimer:** Generated RTL is a **draft only**. Automated retrieval, static lint checks, `iverilog -g2001` syntax checks, and `vvp` simulations do not prove timing closure or synthesis readiness. All generated RTL must be reviewed, simulated, and verified by an RTL engineer before use.

---

## Key Prototype Capabilities
- **Local-Only Inference & Embeddings:** Configured to use only the local Ollama server (`http://127.0.0.1:11434`), with ChromaDB/Streamlit telemetry disabled. *(Note: software configuration alone does not prove a machine is physically air-gapped; physical network isolation must be verified at the system/network level.)*
- **Repository-Aware RTL Drafting (RAG):** Indexes Verilog/SystemVerilog IP modules (`module ... endmodule`), parameters, ports, descriptions, and submodule instantiations into a persistent local ChromaDB vector store (`chroma_db/`), while excluding testbench files (`*_tb.v`, `tb/`) from IP retrieval.
- **Rich Synthetic IP Library (`sample_repo/`):** Includes 31 synthesizable Verilog-2001 modules (`apb_slave_regs`, `arbiter_fixed`, `arbiter_rr`, `axi_lite_slave`, `axi_stream_fifo`, `axis_pipeline_stage`, `barrel_shifter`, `baud_gen`, `clk_divider`, `crc16_ccitt`, `debouncer`, `edge_detector`, `fifo_async_gray`, `fifo_sync`, `gray_counter`, `i2c_master`, `i2c_slave`, `lfsr_prng`, `moving_avg_filter`, `priority_encoder`, `pulse_sync`, `pwm_gen`, `reset_sync`, `skid_buffer`, `spi_master`, `spi_slave`, `sync_2ff`, `timer_32bit`, `uart_rx`, `uart_tx`, `watchdog_timer`) plus 31 matching self-checking testbenches in `sample_repo/tb/`.
- **Side-by-Side Comparison:** Compares **With Repo Knowledge (RAG)** against **Plain AI (No Repo)** on the same specification, highlighting reused IP modules, syntax/simulation metrics, and exact port names.
- **No-Match Handling & Lexical Fallback:** Demonstrates via `specs/spec_no_match.txt` that when no matching IP exists in the repository, the assistant does not fabricate a repo match and still drafts a standalone module, with automatic lexical fallback if ChromaDB/Ollama embeddings are unavailable.
- **Automated Verilog-2001 Syntax, Lint, Synthesis & Simulation:** Compiles drafted RTL and testbenches using `iverilog -g2001 -Wall` (with up to two automated repair attempts if compilation fails), runs enhanced static Verilog-2001 lint checks, optionally runs `verilator --lint-only -Wall`, `yosys` synthesis-readiness (`hierarchy; proc; check`), and `vvp` simulation, and exports `.v`, `_tb.v`, and `.md` reports.
- **IP Library Explorer & CLI (`cli.py`):** Browse, filter, and batch-verify any sample IP directly in the Streamlit UI, or run `python cli.py check`, `python cli.py list-ips`, `python cli.py retrieve --spec ...`, `python cli.py verify-repo`, `python cli.py index`, and `python cli.py generate` from the terminal.

---

## Sample Specifications (`specs/`)
| Spec File | Scenario | Expected Reused Repository IPs |
|---|---|---|
| `spec_uart_ctrl.txt` | Buffered UART TX controller (RAG Match) | `fifo_sync`, `baud_gen`, `uart_tx` |
| `spec_uart_packet_tx.txt` | Packetized UART TX with CRC-16 framing | `fifo_sync`, `crc16_ccitt`, `baud_gen`, `uart_tx` |
| `spec_spi_sensor_if.txt` | Button-triggered SPI sensor reader | `debouncer`, `spi_master`, `fifo_sync` |
| `spec_axi_stream_arb.txt` | Round-robin Valid/Ready stream arbiter | `arbiter_rr`, `skid_buffer` |
| `spec_apb_uart_bridge.txt` | APB-to-UART buffered bridge peripheral | `apb_slave_regs`, `fifo_sync`, `baud_gen`, `uart_tx`, `uart_rx` |
| `spec_watchdog_ctrl.txt` | CDC-safe heartbeat watchdog supervisor | `sync_2ff`, `edge_detector`, `watchdog_timer` |
| `spec_pwm_timer_soc.txt` | AXI-Lite controlled PWM & 32-bit timer | `axi_lite_slave`, `pwm_gen`, `timer_32bit` |
| `spec_cdc_async_bridge.txt` | Dual-clock CDC async FIFO & reset bridge | `reset_sync`, `fifo_async_gray`, `sync_2ff` |
| `spec_axis_packet_mux.txt` | 2-to-1 AXI4-Stream packet mux with CRC-16 | `arbiter_rr`, `axis_pipeline_stage`, `crc16_ccitt` |
| `spec_spi_loopback_test.txt` | SPI master-to-slave loopback with RX FIFO | `spi_master`, `spi_slave`, `fifo_sync` |
| `spec_cdc_pulse_handshake.txt` | Cross-domain pulse transfer & event counter | `reset_sync`, `pulse_sync` |
| `spec_axis_stream_buffer.txt` | AXI4-Stream buffered packet pipeline | `axi_stream_fifo`, `axis_pipeline_stage` |
| `spec_dsp_sensor_filter.txt` | Debounced ADC moving-average filter & WDT | `debouncer`, `moving_avg_filter`, `watchdog_timer` |
| `spec_prng_crc_bist.txt` | LFSR PRNG & CRC-16 BIST signature engine | `lfsr_prng`, `crc16_ccitt`, `clk_divider` |
| `spec_no_match.txt` | Standalone PWM generator (No Repo Match) | None |

---

## Pre-Demo Environment Checklist

### 1. Verify Local Ollama Models
Ensure Ollama is running locally (`http://127.0.0.1:11434`) and check the exact model tags installed:
```bash
ollama list
```
- Confirm a local coding LLM (e.g., Qwen) and the embedding model `nomic-embed-text` are present.
- `nomic-embed-text` is required for RAG embeddings and must be pulled **while online** before an offline demonstration:
```bash
ollama pull nomic-embed-text
```
- Set `RTL_LLM_MODEL` and `RTL_EMBED_MODEL` to the **exact tags** shown by `ollama list`:
```powershell
# Windows PowerShell
$env:RTL_LLM_MODEL = "qwen2.5-coder:7b"
$env:RTL_EMBED_MODEL = "nomic-embed-text"
```
```bash
# Linux / macOS
export RTL_LLM_MODEL="qwen2.5-coder:7b"
export RTL_EMBED_MODEL="nomic-embed-text"
```

### 2. Create Virtual Environment & Install Python Dependencies
```bash
python -m venv .venv
source .venv/bin/activate   # or .\.venv\Scripts\Activate.ps1 on Windows
pip install -r requirements.txt
```
*(Optional: Install **Icarus Verilog** (`iverilog` + `vvp`) and add it to `PATH` to enable automatic Verilog-2001 compilation and simulation in the UI. If absent, those checks cleanly report `skipped`.)*

### 3. Index the Sample Repository
```bash
python indexer.py
```

### 4. Run Unit & RTL Simulation Tests
```bash
python -m unittest discover -s tests -v
```

### 5. Launch the Prototype UI
```bash
streamlit run app.py
```
Open the local URL printed by Streamlit (typically `http://localhost:8501`). See [DEMO_NOTES.md](DEMO_NOTES.md) for the step-by-step demonstration script.
