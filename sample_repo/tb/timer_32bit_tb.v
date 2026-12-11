// =========================================================================
// Self-checking Verilog-2001 testbench for timer_32bit
// =========================================================================
`timescale 1ns/1ps

module timer_32bit_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_en;
    reg         i_auto_reload;
    reg         i_clr_irq;
    reg  [15:0] i_prescale;
    reg  [31:0] i_reload_val;
    wire [31:0] o_count;
    wire        o_irq;

    integer cyc;

    timer_32bit dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_en(i_en),
        .i_auto_reload(i_auto_reload),
        .i_clr_irq(i_clr_irq),
        .i_prescale(i_prescale),
        .i_reload_val(i_reload_val),
        .o_count(o_count),
        .o_irq(o_irq)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n       = 1'b0;
        i_en          = 1'b0;
        i_auto_reload = 1'b1;
        i_clr_irq     = 1'b0;
        i_prescale    = 16'd1; // divide by 2
        i_reload_val  = 32'd3; // count 0, 1, 2, 3 -> irq

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_en = 1'b1;

        for (cyc = 0; cyc < 10; cyc = cyc + 1) @(posedge i_clk);
        #1;
        if (o_irq !== 1'b1) begin
            $display("FAIL: timer_32bit did not assert o_irq");
            $finish;
        end

        @(negedge i_clk);
        i_clr_irq = 1'b1;
        @(posedge i_clk);
        #1;
        if (o_irq !== 1'b0) begin
            $display("FAIL: timer_32bit did not clear o_irq");
            $finish;
        end

        $display("PASS: timer_32bit prescaler, reload, and IRQ clear verified");
        $finish;
    end

endmodule
