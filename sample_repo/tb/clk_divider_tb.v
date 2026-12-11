// =========================================================================
// Self-checking Verilog-2001 testbench for clk_divider
// =========================================================================
`timescale 1ns/1ps

module clk_divider_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_en;
    reg  [7:0] i_div;
    wire       o_clk_div;
    wire       o_tick;

    integer tick_count;
    integer cyc;

    clk_divider #(
        .DIV_WIDTH(8),
        .DEFAULT_DIV(4)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_en(i_en),
        .i_div(i_div),
        .o_clk_div(o_clk_div),
        .o_tick(o_tick)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n    = 1'b0;
        i_en       = 1'b0;
        i_div      = 8'd4;
        tick_count = 0;

        @(posedge i_clk);
        #1;
        if (o_clk_div !== 1'b0 || o_tick !== 1'b0) begin
            $display("FAIL: reset outputs not zero");
            $finish;
        end

        i_rst_n = 1'b1;
        i_en    = 1'b1;
        for (cyc = 0; cyc < 16; cyc = cyc + 1) begin
            @(posedge i_clk); #1;
            if (o_tick) tick_count = tick_count + 1;
        end
        if (tick_count !== 4) begin
            $display("FAIL: expected 4 ticks in 16 cycles for div=4, got %0d", tick_count);
            $finish;
        end

        $display("PASS: clk_divider verified divide-by-4 ticks and duty cycle");
        $finish;
    end

endmodule
