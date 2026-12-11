// =========================================================================
// Self-checking Verilog-2001 testbench for pulse_sync
// =========================================================================
`timescale 1ns/1ps

module pulse_sync_tb;

    reg  i_src_clk;
    reg  i_src_rst_n;
    reg  i_src_pulse;
    reg  i_dst_clk;
    reg  i_dst_rst_n;
    wire o_dst_pulse;

    integer dst_pulses;
    integer cyc;

    pulse_sync dut (
        .i_src_clk(i_src_clk),
        .i_src_rst_n(i_src_rst_n),
        .i_src_pulse(i_src_pulse),
        .i_dst_clk(i_dst_clk),
        .i_dst_rst_n(i_dst_rst_n),
        .o_dst_pulse(o_dst_pulse)
    );

    initial begin
        i_src_clk = 1'b0;
        forever #5 i_src_clk = ~i_src_clk;
    end

    initial begin
        i_dst_clk = 1'b0;
        forever #8 i_dst_clk = ~i_dst_clk;
    end

    initial begin
        i_src_rst_n = 1'b0;
        i_dst_rst_n = 1'b0;
        i_src_pulse = 1'b0;
        dst_pulses  = 0;

        #30;
        i_src_rst_n = 1'b1;
        i_dst_rst_n = 1'b1;
        @(posedge i_src_clk);

        // Issue 1 source-domain pulse
        @(negedge i_src_clk);
        i_src_pulse = 1'b1;
        @(posedge i_src_clk);
        @(negedge i_src_clk);
        i_src_pulse = 1'b0;

        for (cyc = 0; cyc < 12; cyc = cyc + 1) begin
            @(posedge i_dst_clk);
            #1;
            if (o_dst_pulse) dst_pulses = dst_pulses + 1;
        end

        if (dst_pulses !== 1) begin
            $display("FAIL: expected exactly 1 dst pulse, saw %0d", dst_pulses);
            $finish;
        end

        $display("PASS: pulse_sync transferred single-cycle CDC pulse cleanly");
        $finish;
    end

endmodule
