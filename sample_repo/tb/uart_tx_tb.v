// =========================================================================
// Self-checking Verilog-2001 testbench for uart_tx
// =========================================================================
`timescale 1ns/1ps

module uart_tx_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_baud_tick;
    reg        i_tx_start;
    reg  [7:0] i_tx_data;
    wire       o_tx_serial;
    wire       o_tx_busy;

    reg [7:0] captured;
    integer   bit_idx;

    uart_tx #(
        .DATA_WIDTH(8)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_baud_tick(i_baud_tick),
        .i_tx_start(i_tx_start),
        .i_tx_data(i_tx_data),
        .o_tx_serial(o_tx_serial),
        .o_tx_busy(o_tx_busy)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    task step_baud;
        begin
            @(negedge i_clk);
            i_baud_tick = 1'b1;
            @(posedge i_clk);
            @(negedge i_clk);
            i_baud_tick = 1'b0;
            @(posedge i_clk);
            #1;
        end
    endtask

    initial begin
        i_rst_n     = 1'b0;
        i_baud_tick = 1'b0;
        i_tx_start  = 1'b0;
        i_tx_data   = 8'h00;
        captured    = 8'h00;

        @(posedge i_clk);
        @(posedge i_clk);
        if (o_tx_serial !== 1'b1 || o_tx_busy !== 1'b0) begin
            $display("FAIL: reset idle state invalid");
            $finish;
        end

        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_tx_data  = 8'h5A;
        i_tx_start = 1'b1;
        @(posedge i_clk);
        #1;
        @(negedge i_clk);
        i_tx_start = 1'b0;

        // One more clock edge for ST_START to register o_tx_serial = 0
        @(posedge i_clk);
        #1;
        if (o_tx_serial !== 1'b0 || !o_tx_busy) begin
            $display("FAIL: start bit not driven low");
            $finish;
        end

        // Advance into data bits (LSB first)
        for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
            step_baud;
            captured[bit_idx] = o_tx_serial;
        end

        // Advance to stop bit
        step_baud;
        if (o_tx_serial !== 1'b1) begin
            $display("FAIL: stop bit not high");
            $finish;
        end

        // Finish stop bit -> idle
        step_baud;
        if (o_tx_busy !== 1'b0) begin
            $display("FAIL: o_tx_busy should return low");
            $finish;
        end

        if (captured !== 8'h5A) begin
            $display("FAIL: expected 0x5A, captured 0x%02h", captured);
            $finish;
        end

        $display("PASS: uart_tx_tb");
        $finish;
    end

endmodule
