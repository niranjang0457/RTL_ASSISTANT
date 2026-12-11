`timescale 1ns/1ps

module rom_lut_tb;
    reg        i_clk;
    reg        i_rst_n;
    reg        i_en;
    reg  [3:0] i_addr;
    wire [7:0] o_data;
    wire       o_valid;

    rom_lut #(
        .DATA_WIDTH(8),
        .ADDR_WIDTH(4)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_en(i_en),
        .i_addr(i_addr),
        .o_data(o_data),
        .o_valid(o_valid)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    initial begin
        i_rst_n = 1'b0;
        i_en    = 1'b0;
        i_addr  = 4'h0;
        #20;
        i_rst_n = 1'b1;

        @(negedge i_clk);
        i_en   = 1'b1;
        i_addr = 4'h0;
        @(posedge i_clk);
        #1;
        if (!o_valid || o_data !== 8'h00) begin
            $display("FAIL: addr 0 expected 0x00, got 0x%02h", o_data);
            $finish;
        end

        @(negedge i_clk);
        i_addr = 4'h8;
        @(posedge i_clk);
        #1;
        if (!o_valid || o_data !== 8'hB4) begin
            $display("FAIL: addr 8 expected 0xB4, got 0x%02h", o_data);
            $finish;
        end

        @(negedge i_clk);
        i_addr = 4'hF;
        @(posedge i_clk);
        #1;
        if (!o_valid || o_data !== 8'hFF) begin
            $display("FAIL: addr F expected 0xFF, got 0x%02h", o_data);
            $finish;
        end

        $display("PASS: rom_lut_tb");
        $finish;
    end
endmodule
