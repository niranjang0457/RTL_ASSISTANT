`timescale 1ns/1ps

module oneshot_timer_tb;
    reg        i_clk;
    reg        i_rst_n;
    reg        i_trigger;
    reg  [7:0] i_duration;
    wire       o_pulse;
    wire       o_done;

    integer pulse_cycles;

    oneshot_timer #(
        .WIDTH(8),
        .RETRIGGERABLE(0)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_trigger(i_trigger),
        .i_duration(i_duration),
        .o_pulse(o_pulse),
        .o_done(o_done)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    initial begin
        i_rst_n    = 1'b0;
        i_trigger  = 1'b0;
        i_duration = 8'd0;
        pulse_cycles = 0;
        #20;
        i_rst_n = 1'b1;

        @(negedge i_clk);
        i_trigger  = 1'b1;
        i_duration = 8'd4;
        @(posedge i_clk);
        #1;
        if (o_pulse) begin
            pulse_cycles = pulse_cycles + 1;
        end
        @(negedge i_clk);
        i_trigger = 1'b0;

        repeat (5) begin
            @(posedge i_clk);
            #1;
            if (o_pulse) begin
                pulse_cycles = pulse_cycles + 1;
            end
        end

        if (pulse_cycles !== 4) begin
            $display("FAIL: expected 4 pulse cycles, got %0d", pulse_cycles);
            $finish;
        end

        $display("PASS: oneshot_timer_tb");
        $finish;
    end
endmodule
