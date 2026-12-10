// =========================================================================
// Self-checking Verilog-2001 testbench for debouncer
// =========================================================================
`timescale 1ns/1ps

module debouncer_tb;

    reg  i_clk;
    reg  i_rst_n;
    reg  i_noisy;
    wire o_clean;
    wire o_rise_pulse;
    wire o_fall_pulse;

    integer cyc;
    integer rise_seen;

    debouncer #(.STABLE_CYCLES(4)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_noisy(i_noisy),
        .o_clean(o_clean),
        .o_rise_pulse(o_rise_pulse),
        .o_fall_pulse(o_fall_pulse)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n   = 1'b0;
        i_noisy   = 1'b0;
        rise_seen = 0;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        // Short 2-cycle glitch should be ignored
        @(negedge i_clk);
        i_noisy = 1'b1;
        @(posedge i_clk);
        @(posedge i_clk);
        @(negedge i_clk);
        i_noisy = 1'b0;
        repeat (4) @(posedge i_clk);
        if (o_clean !== 1'b0) begin
            $display("FAIL: glitch propagated through debouncer");
            $finish;
        end

        // Stable high for > 6 cycles (2 sync + 4 stable)
        @(negedge i_clk);
        i_noisy = 1'b1;
        for (cyc = 0; cyc < 10; cyc = cyc + 1) begin
            @(posedge i_clk);
            #1;
            if (o_rise_pulse) begin
                rise_seen = rise_seen + 1;
            end
        end

        if (o_clean !== 1'b1 || rise_seen !== 1) begin
            $display("FAIL: expected clean=1 and 1 rise pulse, got clean=%b rise=%0d", o_clean, rise_seen);
            $finish;
        end

        $display("PASS: debouncer_tb");
        $finish;
    end

endmodule
