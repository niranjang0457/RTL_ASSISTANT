# Local RTL-Assistant — Spec-to-RTL RAG Prototype

A local-only, privacy-first **Spec-to-RTL** engineering assistant built with **Ollama**, **ChromaDB**, **Starlette + Uvicorn** (custom minimal offline Web UI), **Streamlit** (legacy UI), and open-source EDA tools (**Icarus Verilog**, **Verilator**, **Yosys**).

All demonstration files in this repository (`sample_repo/` and `specs/`) are **100% synthetic public examples** designed to show how an organization can index its internal IP library locally and draft **Verilog-2001** RTL without sending specifications or proprietary RTL to external cloud APIs.

> **Engineering Disclaimer:** Generated RTL is a **draft only**. Automated retrieval, static lint checks, `iverilog -g2001` syntax checks, `vvp` simulations, Verilator lint, and Yosys synthesis checks do not prove timing closure or silicon readiness. All generated RTL must be reviewed, simulated, and verified by an RTL engineer before use.

---

## How It Works (Architecture & Pipeline)

1. **Local IP Indexing (`indexer.py`)**
   - Scans `sample_repo/` for `.v` and `.sv` IP modules (automatically excluding testbenches in `tb/` or `*_tb.v`).
   - Extracts module names, parameters, ports, `// Description:` headers, and submodule instantiations.
   - Embeds chunks using local Ollama (`nomic-embed-text`) and stores them in a persistent local ChromaDB collection (`chroma_db/`).

2. **Hybrid Retrieval + Submodule Dependency Expansion (`rtl_agent.py`)**
   - Combines **exact module-name matching** with **local ChromaDB vector search**.
   - Automatically falls back to **weighted lexical retrieval** (scoring module names, descriptions, and ports) if ChromaDB or Ollama embeddings are unavailable.
   - Expands retrieved results with **direct submodule dependencies** (for example, retrieving `axi_stream_fifo` also surfaces `fifo_sync`) so the LLM receives complete interface context.

3. **Verilog-2001 Drafting & Automated Repair (`rtl_agent.py`)**
   - Prompts the local Ollama coding model (`qwen2.5-coder:7b` by default) to draft pure Verilog-2001 RTL + a self-checking testbench using strict coding conventions (`i_rst_n`, `i_`/`o_` prefixes, `_q`/`_d` registers, `ST_` FSM states, named port connections).
   - **Syntax Repair Loop:** Compiles with `iverilog -g2001 -Wall`; if compilation fails, feeds the compiler error back to the LLM for up to **2 automated repair attempts**.
   - **Simulation-Feedback Repair:** Runs `vvp` simulation (with VCD waveform capture); if simulation fails, attempts **1 simulation-feedback repair**.

4. **Multi-Tool Verification & Reporting**
   - **Static Verilog-2001 Lint (`lint_rtl`):** Flags SystemVerilog-only keywords (`logic`, `always_ff`, `always_comb`, `enum`, `typedef`, `$clog2`), missing `i_rst_n`, missing `default:` branches in `case`, blocking/non-blocking misuse, explicit combinational sensitivity lists, unbalanced `module`/`endmodule`, and non-synthesizable constructs (`initial`, `#` delays, `$display`/`$finish` in RTL).
   - **Verilator (`verilator --lint-only -Wall`):** Strict lint check (optional; skipped cleanly if not installed).
   - **Yosys (`hierarchy; proc; opt_clean; check -assert; stat`):** Synthesis-readiness check reporting total cells, flip-flops, combinational cells, and wires (optional; skipped cleanly if not installed).
   - **Exports:** Saves or downloads `.v`, `_tb.v`, `.vcd` waveforms, and unified `.md` verification reports.

---

## Repository Structure

```text
RTL_Assistant/
├── web_ui.py               # Minimal offline Web UI server (Starlette + Uvicorn on port 8502)
├── static/
│   └── index.html          # BEL · RTL Studio frontend (Live 4-gate editor, SVG Logic Analyzer, Schematic, Audit Drawer)
├── app.py                  # Legacy Streamlit UI (Workbench + IP Library Explorer)
├── cli.py                  # Command-line interface (check, list-ips, instantiate, retrieve, verify-repo, index, generate)
├── rtl_agent.py            # RAG retrieval, LLM drafting, repair loops, lint, Verilator/Yosys/vvp runners
├── indexer.py              # Verilog parser & ChromaDB/Ollama local indexer
├── config.py               # Telemetry-off flags, local paths, Ollama endpoint & model settings
├── sample_repo/            # 40 synthetic Verilog-2001 IP modules
│   └── tb/                 # 40 matching self-checking Verilog-2001 testbenches
├── specs/                  # 15 sample specification files (.txt)
├── tests/                  # Unit & full-repo simulation tests (unittest)
├── outputs/                # Saved generated RTL, testbenches, and Markdown reports
└── requirements.txt        # Python dependencies
```

---

## Synthetic IP Library (`sample_repo/` — 40 Modules)

| Category | Modules |
|---|---|
| **Bus & Streaming Interfaces** | `apb_slave_regs`, `axi_lite_slave`, `axi_stream_fifo`, `axis_pipeline_stage`, `skid_buffer` |
| **CDC & Reset** | `fifo_async_gray`, `gray_counter`, `pulse_sync`, `reset_sync`, `sync_2ff` |
| **Buffers & Arbiters** | `arbiter_fixed`, `arbiter_rr`, `fifo_sync`, `priority_encoder` |
| **Serial Peripherals** | `baud_gen`, `i2c_master`, `i2c_slave`, `spi_master`, `spi_slave`, `uart_rx`, `uart_tx` |
| **DSP, Math & Timing** | `barrel_shifter`, `clk_divider`, `crc16_ccitt`, `lfsr_prng`, `moving_avg_filter`, `pwm_gen`, `timer_32bit`, `watchdog_timer` |
| **Input Conditioning** | `debouncer`, `edge_detector` |

Every module in `sample_repo/` has a matching self-checking testbench in `sample_repo/tb/<module>_tb.v` that prints `PASS:` or `FAIL:` and finishes cleanly.

---

## Sample Specifications (`specs/` — 15 Scenarios)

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
| `spec_dual_port_fifo_buffer.txt` | Dual-port RAM ring buffer with Gray pointers | `dual_port_ram`, `bin_to_gray`, `gray_to_bin` |
| `spec_audio_i2s_dac_if.txt` | Stereo I2S audio DAC feeder | `fifo_sync`, `clk_divider`, `i2s_tx` |
| `spec_soc_axi_lite_bridge.txt` | Supervised AXI4-Lite SoC register bridge | `axi_lite_master`, `axi_lite_slave`, `watchdog_timer` |
| `spec_no_match.txt` | Standalone PWM generator (No Repo Match) | None |

---

## Setup & Installation

### 1. Python Environment
```bash
python -m venv .venv
source .venv/bin/activate   # Windows: .\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

### 2. Local Ollama Models (Required for LLM Generation & Vector Embeddings)
Ensure Ollama is running locally (`http://127.0.0.1:11434`) and pull your models while online:
```bash
ollama pull qwen2.5-coder:7b
ollama pull nomic-embed-text
ollama list
```
Set environment variables if your model tags differ from the defaults:
```bash
# Linux / macOS
export RTL_LLM_MODEL="qwen2.5-coder:7b"
export RTL_EMBED_MODEL="nomic-embed-text"
```
```powershell
# Windows PowerShell
$env:RTL_LLM_MODEL = "qwen2.5-coder:7b"
$env:RTL_EMBED_MODEL = "nomic-embed-text"
```
*(Note: Telemetry and offline environment variables are set in `config.py`, but software configuration alone does not prove physical air-gapped isolation.)*

### 3. EDA Tools (Optional, Recommended)
- **Icarus Verilog (`iverilog` + `vvp`):** Enables Verilog-2001 compilation, automated syntax repair, and simulation.
- **Verilator (`verilator`):** Enables strict `--lint-only -Wall` checks.
- **Yosys (`yosys`):** Enables synthesis-readiness checks and cell/flip-flop statistics.

If any EDA tool is absent from `PATH`, its checks cleanly report `skipped`.

---

## Usage

### Minimal Offline Web UI — BEL · RTL Studio (Recommended)
```bash
python web_ui.py
```
Open `http://127.0.0.1:8502` in your browser:
- **Workbench:** Load a sample spec (or import `.txt`, `.md`, or text-based `.pdf`), preview RAG/lexical IP matches, or click **Draft & Verify RTL** (`RAG Draft` or `RAG vs Plain`).
- **Live Edit & 4-Gate Re-Verify:** Toggle **Live Edit** (or click **Open in Workbench** from any IP) to edit Verilog-2001 RTL/testbenches and run `iverilog`, `Verilator`, `Yosys`, and `vvp` in real time—even when Ollama is offline.
- **Interactive SVG Logic Analyzer & Block Schematic:** Hover waveforms for a live timestamp/signal HUD, filter signals, zoom `1x/2x/4x`, export `.vcd`, and inspect directional port/submodule schematics.
- **BEL Compliance Scorecard & Yosys Breakdown:** View a `0–100%` Verilog-2001 compliance grade alongside Yosys cell-type counts and sequential/combinational footprint.
- **Command Palette (`Ctrl+K` / `Cmd+K`) & Air-Gap Audit Drawer:** Jump across all 40 IPs and 18 spec presets, or inspect localhost-only inference, disabled telemetry flags, and local EDA tool versions.
- **IP Catalog:** Filter all 40 modules, copy instantiation templates, run **4-Gate Verify** per module, or run **Batch Verify** across the entire catalog.

### Legacy Streamlit Web UI
```bash
streamlit run app.py
```
Open `http://localhost:8501` in your browser.

### Command-Line Interface (`cli.py`)
```bash
# Check Ollama, models, ChromaDB index, and installed EDA tools
python cli.py check

# List all 40 sample_repo IPs (add --json for machine-readable output)
python cli.py list-ips

# Print a ready-to-paste Verilog-2001 instantiation template
python cli.py instantiate dual_port_ram

# Preview RAG/lexical retrieval for a spec (works even without Ollama)
python cli.py retrieve --spec specs/spec_prng_crc_bist.txt

# Build or rebuild the local ChromaDB vector index
python cli.py index

# Compile and simulate all 40 sample_repo IPs (with optional Yosys & Verilator)
python cli.py verify-repo --yosys --verilator

# Generate RTL from a specification (--no-rag for Plain AI, --sim for vvp, --save to outputs/)
python cli.py generate --spec specs/spec_uart_ctrl.txt --sim --save
```

### Run Unit & RTL Simulation Tests
```bash
python -m unittest discover -s tests -v
```

See [DEMO_NOTES.md](DEMO_NOTES.md) for a step-by-step demonstration script.
