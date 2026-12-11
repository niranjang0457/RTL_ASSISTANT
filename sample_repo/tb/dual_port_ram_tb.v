`timescale 1ns/1ps

module dual_port_ram_tb;
    localparam DATA_WIDTH = 8;
    localparam ADDR_WIDTH = 4;

    reg                   i_clk;
    reg                   i_rst_n;
    reg                   i_we_a;
    reg  [ADDR_WIDTH-1:0] i_addr_a;
    reg  [DATA_WIDTH-1:0] i_wdata_a;
    reg                   i_re_b;
    reg  [ADDR_WIDTH-1:0] i_addr_b;
    wire [DATA_WIDTH-1:0] o_rdata_b;

    dual_port_ram #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_we_a(i_we_a),
        .i_addr_a(i_addr_a),
        .i_wdata_a(i_wdata_a),
        .i_re_b(i_re_b),
        .i_addr_b(i_addr_b),
        .o_rdata_b(o_rdata_b)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    initial begin
        i_rst_n   = 1'b0;
        i_we_a    = 1'b0;
        i_addr_a  = 4'd0;
        i_wdata_a = 8'd0;
        i_re_b    = 1'b0;
        i_addr_b  = 4'd0;
        #20;
        i_rst_n = 1'b1;

        // Write 0xA5 to addr 3
        @(negedge i_clk);
        i_we_a    = 1'b1;
        i_addr_a  = 4'd3;
        i_wdata_a = 8'hA5;
        @(negedge i_clk);
        i_we_a = 1'b0;

        // Read back addr 3
        i_re_b   = 1'b1;
        i_addr_b = 4'd3;
        @(posedge i_clk);
        #1;
        if (o_rdata_b !== 8'hA5) begin
            $display("FAIL: expected 0xA5, got 0x%02h", o_rdata_b);
            $finish;
        end

        // Simultaneous write-first bypass test at addr 7
        @(negedge i_clk);
        i_we_a    = 1'b1;
        i_addr_a  = 4'd7;
        i_wdata_a = 8'h5A;
        i_re_b    = 1'b1;
        i_addr_b  = 4'd7;
        @(posedge i_clk);
        #1;
        if (o_rdata_b !== 8'h5A) begin
            $display("FAIL: bypass expected 0x5A, got 0x%02h", o_rdata_b);
            $finish;
        end

        $display("PASS: dual_port_ram_tb");
        $finish;
    end
endmodule
