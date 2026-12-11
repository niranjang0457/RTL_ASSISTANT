// =========================================================================
// Self-checking Verilog-2001 testbench for axi_lite_slave
// =========================================================================
`timescale 1ns/1ps

module axi_lite_slave_tb;

    localparam ADDR_WIDTH = 4;
    localparam DATA_WIDTH = 32;

    reg                       i_clk;
    reg                       i_rst_n;
    reg  [ADDR_WIDTH-1:0]     i_awaddr;
    reg                       i_awvalid;
    wire                      o_awready;
    reg  [DATA_WIDTH-1:0]     i_wdata;
    reg  [(DATA_WIDTH/8)-1:0] i_wstrb;
    reg                       i_wvalid;
    wire                      o_wready;
    wire [1:0]                o_bresp;
    wire                      o_bvalid;
    reg                       i_bready;
    reg  [ADDR_WIDTH-1:0]     i_araddr;
    reg                       i_arvalid;
    wire                      o_arready;
    wire [DATA_WIDTH-1:0]     o_rdata;
    wire [1:0]                o_rresp;
    wire                      o_rvalid;
    reg                       i_rready;

    reg [31:0] rd_val;

    axi_lite_slave #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_awaddr(i_awaddr),
        .i_awvalid(i_awvalid),
        .o_awready(o_awready),
        .i_wdata(i_wdata),
        .i_wstrb(i_wstrb),
        .i_wvalid(i_wvalid),
        .o_wready(o_wready),
        .o_bresp(o_bresp),
        .o_bvalid(o_bvalid),
        .i_bready(i_bready),
        .i_araddr(i_araddr),
        .i_arvalid(i_arvalid),
        .o_arready(o_arready),
        .o_rdata(o_rdata),
        .o_rresp(o_rresp),
        .o_rvalid(o_rvalid),
        .i_rready(i_rready)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    task axi_write;
        input [3:0]  addr;
        input [31:0] data;
        input [3:0]  strb;
        integer timeout;
        begin
            @(negedge i_clk);
            i_awaddr  = addr;
            i_awvalid = 1'b1;
            i_wdata   = data;
            i_wstrb   = strb;
            i_wvalid  = 1'b1;
            i_bready  = 1'b1;

            timeout = 0;
            while (!o_bvalid && timeout < 20) begin
                @(posedge i_clk);
                #1;
                if (o_awready) i_awvalid = 1'b0;
                if (o_wready)  i_wvalid  = 1'b0;
                timeout = timeout + 1;
            end
            if (!o_bvalid || o_bresp !== 2'b00) begin
                $display("FAIL: AXI write timeout or bad bresp");
                $finish;
            end
            @(posedge i_clk);
            #1;
            i_bready = 1'b0;
        end
    endtask

    task axi_read;
        input  [3:0]  addr;
        output [31:0] data;
        integer timeout;
        begin
            @(negedge i_clk);
            i_araddr  = addr;
            i_arvalid = 1'b1;
            i_rready  = 1'b1;
            timeout   = 0;
            while (!o_rvalid && timeout < 20) begin
                @(posedge i_clk);
                #1;
                if (o_arready) i_arvalid = 1'b0;
                timeout = timeout + 1;
            end
            if (!o_rvalid || o_rresp !== 2'b00) begin
                $display("FAIL: AXI read timeout or bad rresp");
                $finish;
            end
            data = o_rdata;
            @(posedge i_clk);
            #1;
            i_arvalid = 1'b0;
            i_rready  = 1'b0;
        end
    endtask

    initial begin
        i_rst_n   = 1'b0;
        i_awaddr  = 4'h0;
        i_awvalid = 1'b0;
        i_wdata   = 32'h0;
        i_wstrb   = 4'h0;
        i_wvalid  = 1'b0;
        i_bready  = 1'b0;
        i_araddr  = 4'h0;
        i_arvalid = 1'b0;
        i_rready  = 1'b0;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        axi_write(4'h0, 32'hCAFE_BABE, 4'b1111);
        axi_write(4'h4, 32'h1234_5678, 4'b1111);
        // Byte-masked write to upper 2 bytes of DATA_REG
        axi_write(4'h4, 32'hABCD_0000, 4'b1100);

        axi_read(4'h0, rd_val);
        if (rd_val !== 32'hCAFE_BABE) begin
            $display("FAIL: CTRL_REG expected 0xCAFEBABE, got 0x%08h", rd_val);
            $finish;
        end

        axi_read(4'h4, rd_val);
        if (rd_val !== 32'hABCD_5678) begin
            $display("FAIL: DATA_REG expected 0xABCD5678, got 0x%08h", rd_val);
            $finish;
        end

        $display("PASS: axi_lite_slave write/read and WSTRB masking verified");
        $finish;
    end

endmodule
