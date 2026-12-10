# Demo Walkthrough Notes (Synthetic Public Demo)

This demo uses **only synthetic example Verilog-2001 modules and synthetic specifications**. It does not use any real-company or confidential RTL.

## 1. Index the Sample Repository
Run the indexer (or click **Re-index Sample Repo** in the Streamlit sidebar):
```bash
python indexer.py
```
Expected result: `12` IP files (`arbiter_rr.v`, `axi_lite_slave.v`, `baud_gen.v`, `crc16_ccitt.v`, `debouncer.v`, `fifo_sync.v`, `i2c_master.v`, `skid_buffer.v`, `spi_master.v`, `sync_2ff.v`, `uart_rx.v`, `uart_tx.v`), `12` modules, `12` chunks stored in `chroma_db/` (testbenches under `sample_repo/tb/` are excluded from IP retrieval).

## 2. Generate `uart_ctrl` with RAG Enabled (`specs/spec_uart_ctrl.txt`)
1. Load `spec_uart_ctrl.txt` in the UI and click **Generate RTL (RAG vs Plain AI)**.
2. In the **With Repo Knowledge (RAG)** tab, verify that retrieval surfaces:
   - `fifo_sync` (`fifo_sync.v`)
   - `baud_gen` (`baud_gen.v`)
   - `uart_tx` (`uart_tx.v`)
3. Observe how the RAG draft instantiates `fifo_sync`, `baud_gen`, and `uart_tx` using their exact module and port names (`i_clk`, `i_rst_n`, `i_wr_en`, `i_wr_data`, `o_full`, `o_empty`, `o_baud_tick`, `i_tx_start`, `o_tx_serial`, `o_tx_busy`), whereas Plain AI guesses generic module/port names.

## 3. Try Additional Multi-IP Composition Specs
Use the **Sample Specifications** dropdown to test:
- `spec_uart_packet_tx.txt`: Composes `fifo_sync`, `crc16_ccitt`, `baud_gen`, and `uart_tx`.
- `spec_spi_sensor_if.txt`: Composes `debouncer`, `spi_master`, and `fifo_sync`.
- `spec_axi_stream_arb.txt`: Composes `arbiter_rr` and `skid_buffer`.

## 4. Generate `pwm_generator` (`specs/spec_no_match.txt`)
1. Load `spec_no_match.txt` and click **Generate RTL (RAG vs Plain AI)**.
2. Because `pwm_generator` does not exist in `sample_repo/`, no matching `pwm_generator` IP is found in the repository (only unrelated modules may appear with low vector similarity, and none are referenced in the generated RTL).
3. The local model still drafts a standalone `pwm_generator` module and testbench from the specification.

## 5. Verification Disclaimer
- RAG retrieval, static lint notes, `iverilog -g2001` syntax checks, and `vvp` simulations **do not prove functional correctness, timing closure, or synthesis quality**.
- All generated RTL is a **draft** and must be reviewed, simulated, and verified by an RTL engineer before use.
