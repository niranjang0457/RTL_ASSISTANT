// =========================================================================
// Self-checking Verilog-2001 testbench for edge_detector
// =========================================================================
`timescale 1ns/1ps

module edge_detector_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg  [1:0] i_sig;
    wire [1:0] o_rise_pulse;
    wire [1:0] o_fall_pulse;
    wire [1:0] o_any_pulse;

    edge_detector #(
        .WIDTH(2),
        .RESET_VAL(0)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_sig(i_sig),
        .o_rise_pulse(o_rise_pulse),
        .o_fall_pulse(o_fall_pulse),
        .o_any_pulse(o_any_pulse)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n = 1'b0;
        i_sig   = 2'b00;
        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        // Rising edge on bit 0
        @(negedge i_clk);
        i_sig = 2'b01;
        #1;
        if (o_rise_pulse !== 2'b01 || o_fall_pulse !== 2'b00 || o_any_pulse !== 2'b01) begin
            $display("FAIL: rising edge pulse mismatch");
            $finish;
        end
        @(posedge i_clk);
        #1;
        if (o_rise_pulse !== 2'b00 || o_any_pulse !== 2'b00) begin
            $display("FAIL: rising edge pulse did not clear after clock");
            $finish;
        end

        // Falling edge on bit 0, rising on bit 1
        @(negedge i_clk);
        i_sig = 2'b10;
        #1;
        if (o_rise_pulse !== 2'b10 || o_fall_pulse !== 2'b01 || o_any_pulse !== 2'b11) begin
            $display("FAIL: simultaneous rise/fall mismatch");
            $finish;
        end

        $display("PASS: edge_detector verified rise, fall, and any-edge pulses");
        $finish;
    end

endmodule
