// =========================================================================
// Self-checking Verilog-2001 testbench for baud_gen
// =========================================================================
`timescale 1ns/1ps

module baud_gen_tb;

    reg  i_clk;
    reg  i_rst_n;
    reg  i_enable;
    wire o_baud_tick;

    integer tick_count;
    integer cyc;

    baud_gen #(
        .CLK_FREQ_HZ(100),
        .BAUD_RATE(10)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_enable(i_enable),
        .o_baud_tick(o_baud_tick)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n    = 1'b0;
        i_enable   = 1'b0;
        tick_count = 0;

        @(posedge i_clk);
        @(posedge i_clk);
        if (o_baud_tick !== 1'b0) begin
            $display("FAIL: o_baud_tick not 0 during reset");
            $finish;
        end

        i_rst_n  = 1'b1;
        i_enable = 1'b1;

        for (cyc = 0; cyc < 30; cyc = cyc + 1) begin
            @(posedge i_clk);
            #1;
            if (o_baud_tick) begin
                tick_count = tick_count + 1;
            end
        end

        if (tick_count !== 3) begin
            $display("FAIL: expected 3 baud ticks in 30 cycles, got %0d", tick_count);
            $finish;
        end

        i_enable = 1'b0;
        @(posedge i_clk);
        #1;
        if (o_baud_tick !== 1'b0) begin
            $display("FAIL: o_baud_tick should be 0 when disabled");
            $finish;
        end

        $display("PASS: baud_gen_tb");
        $finish;
    end

endmodule
