// =========================================================================
// Self-checking Verilog-2001 testbench for spi_slave
// =========================================================================
`timescale 1ns/1ps

module spi_slave_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_sclk;
    reg        i_cs_n;
    reg        i_mosi;
    wire       o_miso;
    reg  [7:0] i_tx_data;
    wire [7:0] o_rx_data;
    wire       o_rx_valid;

    reg [7:0] mosi_byte;
    reg [7:0] miso_captured;
    reg       saw_valid;
    integer   b;

    spi_slave #(.DATA_WIDTH(8)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_sclk(i_sclk),
        .i_cs_n(i_cs_n),
        .i_mosi(i_mosi),
        .o_miso(o_miso),
        .i_tx_data(i_tx_data),
        .o_rx_data(o_rx_data),
        .o_rx_valid(o_rx_valid)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    always @(posedge i_clk) begin
        if (o_rx_valid) saw_valid <= 1'b1;
    end

    initial begin
        i_rst_n       = 1'b0;
        i_sclk        = 1'b0;
        i_cs_n        = 1'b1;
        i_mosi        = 1'b0;
        i_tx_data     = 8'h3C;
        mosi_byte     = 8'hA5;
        miso_captured = 8'h00;
        saw_valid     = 1'b0;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;
        repeat (4) @(posedge i_clk);

        i_cs_n = 1'b0;
        repeat (4) @(posedge i_clk);

        for (b = 7; b >= 0; b = b - 1) begin
            i_mosi = mosi_byte[b];
            repeat (4) @(posedge i_clk);
            i_sclk = 1'b1;
            repeat (4) @(posedge i_clk);
            miso_captured = {miso_captured[6:0], o_miso};
            i_sclk = 1'b0;
            repeat (4) @(posedge i_clk);
        end

        i_cs_n = 1'b1;
        repeat (4) @(posedge i_clk);

        if (!saw_valid || o_rx_data !== 8'hA5) begin
            $display("FAIL: spi_slave RX expected 0xA5, got 0x%02h (valid=%b)", o_rx_data, saw_valid);
            $finish;
        end
        if (miso_captured !== 8'h3C) begin
            $display("FAIL: spi_slave MISO expected 0x3C, got 0x%02h", miso_captured);
            $finish;
        end

        $display("PASS: spi_slave Mode-0 RX=0x%02h TX=0x%02h verified", o_rx_data, miso_captured);
        $finish;
    end

endmodule
