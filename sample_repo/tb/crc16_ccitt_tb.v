// =========================================================================
// Self-checking Verilog-2001 testbench for crc16_ccitt
// =========================================================================
`timescale 1ns/1ps

module crc16_ccitt_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_clear;
    reg         i_data_valid;
    reg  [7:0]  i_data;
    wire [15:0] o_crc;

    integer idx;
    reg [7:0] msg [0:8];

    crc16_ccitt dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_clear(i_clear),
        .i_data_valid(i_data_valid),
        .i_data(i_data),
        .o_crc(o_crc)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        // Standard test vector: ASCII "123456789" -> 0x29B1 for CRC-16-CCITT-FALSE
        msg[0] = "1"; msg[1] = "2"; msg[2] = "3";
        msg[3] = "4"; msg[4] = "5"; msg[5] = "6";
        msg[6] = "7"; msg[7] = "8"; msg[8] = "9";

        i_rst_n      = 1'b0;
        i_clear      = 1'b0;
        i_data_valid = 1'b0;
        i_data       = 8'h00;

        @(posedge i_clk);
        @(posedge i_clk);
        if (o_crc !== 16'hFFFF) begin
            $display("FAIL: expected init 0xFFFF, got 0x%04h", o_crc);
            $finish;
        end

        i_rst_n = 1'b1;
        for (idx = 0; idx < 9; idx = idx + 1) begin
            @(negedge i_clk);
            i_data_valid = 1'b1;
            i_data       = msg[idx];
            @(posedge i_clk);
            #1;
        end
        @(negedge i_clk);
        i_data_valid = 1'b0;

        if (o_crc !== 16'h29B1) begin
            $display("FAIL: expected 0x29B1 for '123456789', got 0x%04h", o_crc);
            $finish;
        end

        $display("PASS: crc16_ccitt_tb");
        $finish;
    end

endmodule
