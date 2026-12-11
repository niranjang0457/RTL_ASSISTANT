`timescale 1ns/1ps

module bcd_counter_tb;
    reg        i_clk;
    reg        i_rst_n;
    reg        i_clear;
    reg        i_load;
    reg  [3:0] i_load_val;
    reg        i_en;
    wire [3:0] o_bcd;
    wire       o_carry;

    bcd_counter dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_clear(i_clear),
        .i_load(i_load),
        .i_load_val(i_load_val),
        .i_en(i_en),
        .o_bcd(o_bcd),
        .o_carry(o_carry)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    initial begin
        i_rst_n    = 1'b0;
        i_clear    = 1'b0;
        i_load     = 1'b0;
        i_load_val = 4'd0;
        i_en       = 1'b0;
        #20;
        i_rst_n = 1'b1;

        // Count 0..9 and verify wrap + carry
        @(negedge i_clk);
        i_en = 1'b1;
        repeat (9) @(posedge i_clk);
        #1;
        if (o_bcd !== 4'd9 || !o_carry) begin
            $display("FAIL: expected bcd=9 and carry=1, got bcd=%0d carry=%b", o_bcd, o_carry);
            $finish;
        end

        @(posedge i_clk);
        #1;
        if (o_bcd !== 4'd0) begin
            $display("FAIL: expected wrap to 0, got %0d", o_bcd);
            $finish;
        end

        // Load 7
        @(negedge i_clk);
        i_en       = 1'b0;
        i_load     = 1'b1;
        i_load_val = 4'd7;
        @(posedge i_clk);
        #1;
        if (o_bcd !== 4'd7) begin
            $display("FAIL: expected load 7, got %0d", o_bcd);
            $finish;
        end

        $display("PASS: bcd_counter_tb");
        $finish;
    end
endmodule
