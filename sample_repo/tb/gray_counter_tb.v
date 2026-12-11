// =========================================================================
// Self-checking Verilog-2001 testbench for gray_counter
// =========================================================================
`timescale 1ns/1ps

module gray_counter_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_inc;
    wire [3:0] o_bin_count;
    wire [3:0] o_gray_count;

    reg [3:0] prev_gray;
    reg [3:0] diff;
    integer   step;

    gray_counter #(.WIDTH(4)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_inc(i_inc),
        .o_bin_count(o_bin_count),
        .o_gray_count(o_gray_count)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n = 1'b0;
        i_inc   = 1'b0;
        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_inc = 1'b1;

        for (step = 0; step < 16; step = step + 1) begin
            prev_gray = o_gray_count;
            @(posedge i_clk);
            #1;
            diff = prev_gray ^ o_gray_count;
            // Exactly 1 bit must change per increment
            if (diff == 4'b0000 || (diff & (diff - 4'd1)) != 4'b0000) begin
                $display("FAIL: Gray step %0d changed multiple/zero bits: %b -> %b", step, prev_gray, o_gray_count);
                $finish;
            end
        end

        $display("PASS: gray_counter verified single-bit Gray transitions across 16 steps");
        $finish;
    end

endmodule
