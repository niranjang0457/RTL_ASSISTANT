// =========================================================================
// Self-checking Verilog-2001 testbench for watchdog_timer
// =========================================================================
`timescale 1ns/1ps

module watchdog_timer_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_en;
    reg         i_kick;
    reg  [15:0] i_timeout_val;
    wire        o_wdt_reset_pulse;
    wire        o_expired;

    integer cyc;

    watchdog_timer #(
        .CNT_WIDTH(16),
        .PULSE_CYCLES(3)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_en(i_en),
        .i_kick(i_kick),
        .i_timeout_val(i_timeout_val),
        .o_wdt_reset_pulse(o_wdt_reset_pulse),
        .o_expired(o_expired)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n       = 1'b0;
        i_en          = 1'b0;
        i_kick        = 1'b0;
        i_timeout_val = 16'd5;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_en = 1'b1;

        // Kick before timeout
        for (cyc = 0; cyc < 4; cyc = cyc + 1) @(posedge i_clk);
        @(negedge i_clk);
        i_kick = 1'b1;
        @(posedge i_clk);
        @(negedge i_clk);
        i_kick = 1'b0;
        if (o_expired !== 1'b0) begin
            $display("FAIL: watchdog expired despite kick");
            $finish;
        end

        // Now let it expire
        for (cyc = 0; cyc < 8; cyc = cyc + 1) @(posedge i_clk);
        #1;
        if (o_expired !== 1'b1) begin
            $display("FAIL: watchdog did not expire when starved");
            $finish;
        end

        // Wait for pulse to deassert
        for (cyc = 0; cyc < 4; cyc = cyc + 1) @(posedge i_clk);
        #1;
        if (o_wdt_reset_pulse !== 1'b0) begin
            $display("FAIL: watchdog reset pulse did not deassert");
            $finish;
        end

        $display("PASS: watchdog_timer kick and timeout pulse verified");
        $finish;
    end

endmodule
