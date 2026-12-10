// =========================================================================
// Self-checking Verilog-2001 testbench for fifo_sync
// =========================================================================
`timescale 1ns/1ps

module fifo_sync_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_wr_en;
    reg  [7:0] i_wr_data;
    reg        i_rd_en;
    wire [7:0] o_rd_data;
    wire       o_full;
    wire       o_empty;

    integer idx;

    fifo_sync #(
        .DATA_WIDTH(8),
        .DEPTH(4)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_wr_en(i_wr_en),
        .i_wr_data(i_wr_data),
        .i_rd_en(i_rd_en),
        .o_rd_data(o_rd_data),
        .o_full(o_full),
        .o_empty(o_empty)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n   = 1'b0;
        i_wr_en   = 1'b0;
        i_wr_data = 8'd0;
        i_rd_en   = 1'b0;

        @(posedge i_clk);
        @(posedge i_clk);
        if (!o_empty || o_full) begin
            $display("FAIL: FIFO reset state invalid");
            $finish;
        end

        i_rst_n = 1'b1;

        // Fill all 4 entries
        for (idx = 0; idx < 4; idx = idx + 1) begin
            @(negedge i_clk);
            i_wr_en   = 1'b1;
            i_wr_data = 8'hA0 + idx[7:0];
        end
        @(negedge i_clk);
        i_wr_en = 1'b0;

        if (!o_full || o_empty) begin
            $display("FAIL: FIFO should be full after 4 writes");
            $finish;
        end

        // Read back and verify ordering
        for (idx = 0; idx < 4; idx = idx + 1) begin
            @(negedge i_clk);
            i_rd_en = 1'b1;
            @(posedge i_clk);
            #1;
            if (o_rd_data !== (8'hA0 + idx[7:0])) begin
                $display("FAIL: expected 0x%02h, got 0x%02h", 8'hA0 + idx[7:0], o_rd_data);
                $finish;
            end
        end
        @(negedge i_clk);
        i_rd_en = 1'b0;

        if (!o_empty || o_full) begin
            $display("FAIL: FIFO should be empty after 4 reads");
            $finish;
        end

        $display("PASS: fifo_sync_tb");
        $finish;
    end

endmodule
