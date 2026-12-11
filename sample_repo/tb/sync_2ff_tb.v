// =========================================================================
// Self-checking Verilog-2001 testbench for sync_2ff
// =========================================================================
`timescale 1ns/1ps

module sync_2ff_tb;

    localparam WIDTH  = 4;
    localparam STAGES = 3;

    reg              i_clk;
    reg              i_rst_n;
    reg  [WIDTH-1:0] i_async_data;
    wire [WIDTH-1:0] o_sync_data;

    sync_2ff #(
        .WIDTH(WIDTH),
        .STAGES(STAGES)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_async_data(i_async_data),
        .o_sync_data(o_sync_data)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n      = 1'b0;
        i_async_data = 4'hA;

        @(posedge i_clk);
        @(posedge i_clk);
        #1;
        if (o_sync_data !== 4'h0) begin
            $display("FAIL: reset output expected 0x0, got 0x%0h", o_sync_data);
            $finish;
        end

        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_async_data = 4'hC;

        // After 1 and 2 posedges, 3-stage pipeline should still hold 0
        @(posedge i_clk); #1;
        if (o_sync_data !== 4'h0) begin
            $display("FAIL: stage 1 leaked early");
            $finish;
        end
        @(posedge i_clk); #1;
        if (o_sync_data !== 4'h0) begin
            $display("FAIL: stage 2 leaked early");
            $finish;
        end
        // After 3rd posedge, output must equal 4'hC
        @(posedge i_clk); #1;
        if (o_sync_data !== 4'hC) begin
            $display("FAIL: expected 0xC after 3 stages, got 0x%0h", o_sync_data);
            $finish;
        end

        $display("PASS: sync_2ff verified 3-stage CDC pipeline");
        $finish;
    end

endmodule
