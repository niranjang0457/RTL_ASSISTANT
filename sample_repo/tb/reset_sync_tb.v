// =========================================================================
// Self-checking Verilog-2001 testbench for reset_sync
// =========================================================================
`timescale 1ns/1ps

module reset_sync_tb;

    reg  i_clk;
    reg  i_async_rst_n;
    wire o_sync_rst_n;

    reset_sync #(.STAGES(2)) dut (
        .i_clk(i_clk),
        .i_async_rst_n(i_async_rst_n),
        .o_sync_rst_n(o_sync_rst_n)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_async_rst_n = 1'b0;
        #2;
        if (o_sync_rst_n !== 1'b0) begin
            $display("FAIL: async reset did not assert immediately");
            $finish;
        end

        @(negedge i_clk);
        i_async_rst_n = 1'b1;
        @(posedge i_clk); #1;
        if (o_sync_rst_n !== 1'b0) begin
            $display("FAIL: reset deasserted after 1 cycle instead of 2");
            $finish;
        end
        @(posedge i_clk); #1;
        if (o_sync_rst_n !== 1'b1) begin
            $display("FAIL: reset did not deassert after 2 cycles");
            $finish;
        end

        // Async assert between clock edges
        #2;
        i_async_rst_n = 1'b0;
        #1;
        if (o_sync_rst_n !== 1'b0) begin
            $display("FAIL: async re-assert failed");
            $finish;
        end

        $display("PASS: reset_sync async-assert/sync-deassert verified");
        $finish;
    end

endmodule
