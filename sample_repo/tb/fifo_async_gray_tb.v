// =========================================================================
// Self-checking Verilog-2001 testbench for fifo_async_gray
// =========================================================================
`timescale 1ns/1ps

module fifo_async_gray_tb;

    reg        i_wr_clk;
    reg        i_wr_rst_n;
    reg        i_wr_en;
    reg  [7:0] i_wr_data;
    wire       o_wr_full;

    reg        i_rd_clk;
    reg        i_rd_rst_n;
    reg        i_rd_en;
    wire [7:0] o_rd_data;
    wire       o_rd_empty;

    integer i;

    fifo_async_gray #(
        .DATA_WIDTH(8),
        .ADDR_WIDTH(3)
    ) dut (
        .i_wr_clk(i_wr_clk),
        .i_wr_rst_n(i_wr_rst_n),
        .i_wr_en(i_wr_en),
        .i_wr_data(i_wr_data),
        .o_wr_full(o_wr_full),
        .i_rd_clk(i_rd_clk),
        .i_rd_rst_n(i_rd_rst_n),
        .i_rd_en(i_rd_en),
        .o_rd_data(o_rd_data),
        .o_rd_empty(o_rd_empty)
    );

    initial begin
        i_wr_clk = 1'b0;
        forever #5 i_wr_clk = ~i_wr_clk;
    end

    initial begin
        i_rd_clk = 1'b0;
        forever #7 i_rd_clk = ~i_rd_clk;
    end

    initial begin
        i_wr_rst_n = 1'b0;
        i_rd_rst_n = 1'b0;
        i_wr_en    = 1'b0;
        i_rd_en    = 1'b0;
        i_wr_data  = 8'h00;

        #30;
        i_wr_rst_n = 1'b1;
        i_rd_rst_n = 1'b1;
        @(posedge i_wr_clk);

        if (!o_rd_empty || o_wr_full) begin
            $display("FAIL: initial empty/full flags invalid");
            $finish;
        end

        // Write 4 bytes
        for (i = 0; i < 4; i = i + 1) begin
            @(negedge i_wr_clk);
            i_wr_en   = 1'b1;
            i_wr_data = 8'hA0 + i[7:0];
            @(posedge i_wr_clk);
        end
        @(negedge i_wr_clk);
        i_wr_en = 1'b0;

        // Wait for CDC pointer sync into read domain
        repeat (5) @(posedge i_rd_clk);
        if (o_rd_empty) begin
            $display("FAIL: o_rd_empty remained high after writes");
            $finish;
        end

        // Read back 4 bytes
        for (i = 0; i < 4; i = i + 1) begin
            @(negedge i_rd_clk);
            i_rd_en = 1'b1;
            @(posedge i_rd_clk);
            #1;
            if (o_rd_data !== (8'hA0 + i[7:0])) begin
                $display("FAIL: expected 0x%02h, got 0x%02h", 8'hA0 + i[7:0], o_rd_data);
                $finish;
            end
        end
        @(negedge i_rd_clk);
        i_rd_en = 1'b0;

        $display("PASS: fifo_async_gray dual-clock CDC transfer verified");
        $finish;
    end

endmodule
