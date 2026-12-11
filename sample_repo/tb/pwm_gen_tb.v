// =========================================================================
// Self-checking Verilog-2001 testbench for pwm_gen
// =========================================================================
`timescale 1ns/1ps

module pwm_gen_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_en;
    reg  [7:0] i_period;
    reg  [7:0] i_duty;
    wire       o_pwm;
    wire       o_period_tick;

    integer high_cnt;
    integer cyc;

    pwm_gen #(
        .CNT_WIDTH(8)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_en(i_en),
        .i_period(i_period),
        .i_duty(i_duty),
        .o_pwm(o_pwm),
        .o_period_tick(o_period_tick)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n  = 1'b0;
        i_en     = 1'b0;
        i_period = 8'd9; // 10-cycle period (0..9)
        i_duty   = 8'd3; // 30% duty cycle
        high_cnt = 0;

        @(posedge i_clk);
        @(posedge i_clk);
        if (o_pwm !== 1'b0) begin
            $display("FAIL: pwm should be 0 in reset");
            $finish;
        end

        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_en = 1'b1;

        // Wait for first period_tick so buffered period/duty are active
        @(posedge o_period_tick);
        for (cyc = 0; cyc < 10; cyc = cyc + 1) begin
            @(posedge i_clk);
            #1;
            if (o_pwm) high_cnt = high_cnt + 1;
        end

        if (high_cnt !== 3) begin
            $display("FAIL: expected 3 high cycles out of 10, got %0d", high_cnt);
            $finish;
        end

        $display("PASS: pwm_gen generated 30%% duty cycle (3/10 cycles)");
        $finish;
    end

endmodule
