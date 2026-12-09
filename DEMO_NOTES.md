# Demo Walkthrough Notes (Synthetic Public Demo)

This demo uses **only synthetic example Verilog-2001 modules and synthetic specifications**. It does not use any real-company or confidential RTL.

## 1. Index the Sample Repository
Run the indexer (or click **Re-index Sample Repo** in the Streamlit sidebar):
```bash
python indexer.py
```
Expected result: `4` files (`baud_gen.v`, `fifo_sync.v`, `uart_tx.v`, `axi_lite_slave.v`), `4` modules, `4` chunks stored in `chroma_db/`.

## 2. Generate `uart_ctrl` with RAG Enabled (`specs/spec_uart_ctrl.txt`)
1. Load `spec_uart_ctrl.txt` in the UI and click **Generate RTL (RAG vs Plain AI)**.
2. In the **With Repo Knowledge (RAG)** tab, verify that retrieval surfaces:
   - `fifo_sync` (`fifo_sync.v`)
   - `baud_gen` (`baud_gen.v`)
   - `uart_tx` (`uart_tx.v`)
   *(Note: `axi_lite_slave` may also appear in vector search if `TOP_K=4`, or rank lower than the three UART/FIFO modules.)*
3. Observe how the RAG draft instantiates `fifo_sync`, `baud_gen`, and `uart_tx` using their exact module and port names (`i_clk`, `i_rst_n`, `i_wr_en`, `i_wr_data`, `o_full`, `o_empty`, `o_baud_tick`, `i_tx_start`, `o_tx_serial`, `o_tx_busy`), whereas Plain AI guesses generic module/port names.

## 3. Generate `pwm_generator` (`specs/spec_no_match.txt`)
1. Load `spec_no_match.txt` and click **Generate RTL (RAG vs Plain AI)**.
2. Because `pwm_generator` does not exist in `sample_repo/`, no matching `pwm_generator` IP is found in the repository (only unrelated modules may appear with low vector similarity, and none are referenced in the generated RTL).
3. The local model still drafts a standalone `pwm_generator` module and testbench from the specification.

## 4. Verification Disclaimer
- RAG retrieval and `iverilog -g2001` syntax checks **do not prove functional correctness, timing closure, or synthesis quality**.
- All generated RTL is a **draft** and must be reviewed, simulated, and verified by an RTL engineer before use.
