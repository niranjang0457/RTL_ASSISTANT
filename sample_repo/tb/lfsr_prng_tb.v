// =========================================================================
// Self-checking Verilog-2001 testbench for lfsr_prng
// =========================================================================
`timescale 1ns/1ps

module lfsr_prng_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_en;
    reg         i_load;
    reg  [15:0] i_seed;
    wire [15:0] o_data;

    reg  [15:0] prev_val;
    integer     step_idx;

    lfsr_prng #(
        .WIDTH(16),
        .DEFAULT_SEED(16'hACE1)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_en(i_en),
        .i_load(i_load),
        .i_seed(i_seed),
        .o_data(o_data)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n = 1'b0;
        i_en    = 1'b0;
        i_load  = 1'b0;
        i_seed  = 16'h1234;
        @(posedge i_clk);
        #1;
        if (o_data !== 16'hACE1) begin
            $display("FAIL: reset seed expected 0xACE1, got 0x%04h", o_data);
            $finish;
        end

        i_rst_n = 1'b1;
        // Zero seed load must fall back to DEFAULT_SEED to avoid lockup
        @(negedge i_clk);
        i_load = 1'b1;
        i_seed = 16'h0000;
        @(posedge i_clk); #1;
        if (o_data !== 16'hACE1) begin
            $display("FAIL: zero-seed guard failed, got 0x%04h", o_data);
            $finish;
        end

        @(negedge i_clk);
        i_load = 1'b0;
        i_en   = 1'b1;
        for (step_idx = 0; step_idx < 16; step_idx = step_idx + 1) begin
            prev_val = o_data;
            @(posedge i_clk); #1;
            if (o_data === 16'h0000 || o_data === prev_val) begin
                $display("FAIL: LFSR stuck or zero at step %0d", step_idx);
                $finish;
            end
        end

        $display("PASS: lfsr_prng verified seed guard and PRNG sequence");
        $finish;
    end

endmodule
