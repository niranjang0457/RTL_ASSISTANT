// =========================================================================
// Self-checking Verilog-2001 testbench for spi_master
// =========================================================================
`timescale 1ns/1ps

module spi_master_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_start;
    reg  [7:0] i_tx_data;
    wire       i_miso;
    wire [7:0] o_rx_data;
    wire       o_sclk;
    wire       o_mosi;
    wire       o_cs_n;
    wire       o_busy;
    wire       o_done;

    integer timeout;

    // Loopback MOSI -> MISO
    assign i_miso = o_mosi;

    spi_master #(
        .DATA_WIDTH(8),
        .CLK_DIV(4)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_start(i_start),
        .i_tx_data(i_tx_data),
        .i_miso(i_miso),
        .o_rx_data(o_rx_data),
        .o_sclk(o_sclk),
        .o_mosi(o_mosi),
        .o_cs_n(o_cs_n),
        .o_busy(o_busy),
        .o_done(o_done)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n   = 1'b0;
        i_start   = 1'b0;
        i_tx_data = 8'h00;

        @(posedge i_clk);
        @(posedge i_clk);
        if (o_cs_n !== 1'b1 || o_busy !== 1'b0) begin
            $display("FAIL: SPI reset state invalid");
            $finish;
        end

        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_tx_data = 8'hA5;
        i_start   = 1'b1;
        @(posedge i_clk);
        @(negedge i_clk);
        i_start = 1'b0;

        timeout = 0;
        while (!o_done && timeout < 200) begin
            @(posedge i_clk);
            #1;
            timeout = timeout + 1;
        end

        if (!o_done) begin
            $display("FAIL: SPI transfer timed out");
            $finish;
        end
        if (o_rx_data !== 8'hA5) begin
            $display("FAIL: expected loopback 0xA5, got 0x%02h", o_rx_data);
            $finish;
        end

        $display("PASS: spi_master_tb");
        $finish;
    end

endmodule
