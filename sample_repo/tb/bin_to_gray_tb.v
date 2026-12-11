`timescale 1ns/1ps

module bin_to_gray_tb;
    reg        i_clk;
    reg        i_rst_n;
    reg  [3:0] i_bin;
    wire [3:0] o_gray;

    bin_to_gray #(.WIDTH(4)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_bin(i_bin),
        .o_gray(o_gray)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    integer k;
    reg [3:0] expected;

    initial begin
        i_rst_n = 1'b0;
        i_bin   = 4'd0;
        #20;
        i_rst_n = 1'b1;

        for (k = 0; k < 16; k = k + 1) begin
            @(negedge i_clk);
            i_bin = k[3:0];
            expected = k[3:0] ^ (k[3:0] >> 1);
            @(posedge i_clk);
            #1;
            if (o_gray !== expected) begin
                $display("FAIL: bin=%0d expected gray=%b got=%b", k, expected, o_gray);
                $finish;
            end
        end

        $display("PASS: bin_to_gray_tb");
        $finish;
    end
endmodule
