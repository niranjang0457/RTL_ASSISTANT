`timescale 1ns/1ps

module i2s_tx_tb;
    reg         i_clk;
    reg         i_rst_n;
    reg         i_valid;
    reg  [15:0] i_left_data;
    reg  [15:0] i_right_data;
    wire        o_ready;
    wire        o_bclk;
    wire        o_lrclk;
    wire        o_sdata;

    i2s_tx #(
        .DATA_WIDTH(16),
        .BCLK_DIV(1)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_valid(i_valid),
        .i_left_data(i_left_data),
        .i_right_data(i_right_data),
        .o_ready(o_ready),
        .o_bclk(o_bclk),
        .o_lrclk(o_lrclk),
        .o_sdata(o_sdata)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    integer saw_lrclk_high;
    integer cycles;

    initial begin
        i_rst_n      = 1'b0;
        i_valid      = 1'b0;
        i_left_data  = 16'hA55A;
        i_right_data = 16'h3C3C;
        saw_lrclk_high = 0;
        cycles       = 0;
        #20;
        i_rst_n = 1'b1;

        @(negedge i_clk);
        i_valid = 1'b1;
        @(negedge i_clk);
        i_valid = 1'b0;

        while (!o_ready && cycles < 200) begin
            @(posedge i_clk);
            #1;
            if (o_lrclk) begin
                saw_lrclk_high = 1;
            end
            cycles = cycles + 1;
        end

        if (!o_ready || !saw_lrclk_high) begin
            $display("FAIL: i2s frame did not complete cleanly (ready=%b, lrclk_high=%0d)", o_ready, saw_lrclk_high);
            $finish;
        end

        $display("PASS: i2s_tx_tb");
        $finish;
    end
endmodule
