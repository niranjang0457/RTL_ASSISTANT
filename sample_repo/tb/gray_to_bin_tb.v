`timescale 1ns/1ps

module gray_to_bin_tb;
    reg        i_clk;
    reg        i_rst_n;
    reg  [3:0] i_gray;
    wire [3:0] o_bin;

    gray_to_bin #(.WIDTH(4)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_gray(i_gray),
        .o_bin(o_bin)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    integer k;

    initial begin
        i_rst_n = 1'b0;
        i_gray  = 4'd0;
        #20;
        i_rst_n = 1'b1;

        for (k = 0; k < 16; k = k + 1) begin
            @(negedge i_clk);
            i_gray = k[3:0] ^ (k[3:0] >> 1);
            @(posedge i_clk);
            #1;
            if (o_bin !== k[3:0]) begin
                $display("FAIL: gray=%b expected bin=%0d got=%0d", i_gray, k, o_bin);
                $finish;
            end
        end

        $display("PASS: gray_to_bin_tb");
        $finish;
    end
endmodule
