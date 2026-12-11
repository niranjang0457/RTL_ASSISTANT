`timescale 1ns/1ps

module axi_lite_master_tb;
    reg         i_clk;
    reg         i_rst_n;
    reg         i_start;
    reg         i_write_en;
    reg  [3:0]  i_addr;
    reg  [31:0] i_wdata;
    wire [31:0] o_rdata;
    wire        o_done;
    wire        o_resp_err;
    wire        o_busy;

    wire [3:0]  awaddr;
    wire        awvalid;
    reg         awready;
    wire [31:0] wdata;
    wire [3:0]  wstrb;
    wire        wvalid;
    reg         wready;
    reg  [1:0]  bresp;
    reg         bvalid;
    wire        bready;
    wire [3:0]  araddr;
    wire        arvalid;
    reg         arready;
    reg  [31:0] rdata;
    reg  [1:0]  rresp;
    reg         rvalid;
    wire        rready;

    axi_lite_master #(
        .ADDR_WIDTH(4),
        .DATA_WIDTH(32)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_start(i_start),
        .i_write_en(i_write_en),
        .i_addr(i_addr),
        .i_wdata(i_wdata),
        .o_rdata(o_rdata),
        .o_done(o_done),
        .o_resp_err(o_resp_err),
        .o_busy(o_busy),
        .m_axi_awaddr(awaddr),
        .m_axi_awvalid(awvalid),
        .m_axi_awready(awready),
        .m_axi_wdata(wdata),
        .m_axi_wstrb(wstrb),
        .m_axi_wvalid(wvalid),
        .m_axi_wready(wready),
        .m_axi_bresp(bresp),
        .m_axi_bvalid(bvalid),
        .m_axi_bready(bready),
        .m_axi_araddr(araddr),
        .m_axi_arvalid(arvalid),
        .m_axi_arready(arready),
        .m_axi_rdata(rdata),
        .m_axi_rresp(rresp),
        .m_axi_rvalid(rvalid),
        .m_axi_rready(rready)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    initial begin
        i_rst_n    = 1'b0;
        i_start    = 1'b0;
        i_write_en = 1'b0;
        i_addr     = 4'h0;
        i_wdata    = 32'd0;
        awready    = 1'b1;
        wready     = 1'b1;
        bresp      = 2'b00;
        bvalid     = 1'b0;
        arready    = 1'b1;
        rdata      = 32'hCAFE_BABE;
        rresp      = 2'b00;
        rvalid     = 1'b0;
        #20;
        i_rst_n = 1'b1;

        // Perform a write transaction
        @(negedge i_clk);
        i_start    = 1'b1;
        i_write_en = 1'b1;
        i_addr     = 4'h4;
        i_wdata    = 32'h1234_5678;
        @(negedge i_clk);
        i_start = 1'b0;
        wait (bready);
        @(negedge i_clk);
        bvalid = 1'b1;
        @(posedge o_done);
        #1;
        bvalid = 1'b0;
        if (o_resp_err) begin
            $display("FAIL: write response error");
            $finish;
        end

        // Perform a read transaction
        @(negedge i_clk);
        i_start    = 1'b1;
        i_write_en = 1'b0;
        i_addr     = 4'h4;
        @(negedge i_clk);
        i_start = 1'b0;
        wait (rready);
        @(negedge i_clk);
        rvalid = 1'b1;
        @(posedge o_done);
        #1;
        rvalid = 1'b0;
        if (o_rdata !== 32'hCAFE_BABE || o_resp_err) begin
            $display("FAIL: read expected 0xCAFEBABE, got 0x%08h", o_rdata);
            $finish;
        end

        $display("PASS: axi_lite_master_tb");
        $finish;
    end
endmodule
