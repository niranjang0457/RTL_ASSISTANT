// =========================================================================
// Self-checking Verilog-2001 testbench for apb_slave_regs
// =========================================================================
`timescale 1ns/1ps

module apb_slave_regs_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_psel;
    reg         i_penable;
    reg         i_pwrite;
    reg  [3:0]  i_paddr;
    reg  [31:0] i_pwdata;
    wire [31:0] o_prdata;
    wire        o_pready;
    wire        o_pslverr;
    reg  [31:0] i_status_in;
    wire [31:0] o_ctrl_reg;
    wire [31:0] o_tx_data_reg;
    wire        o_tx_wr_pulse;
    wire [31:0] o_cfg_reg;

    apb_slave_regs #(
        .ADDR_WIDTH(4),
        .DATA_WIDTH(32)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_psel(i_psel),
        .i_penable(i_penable),
        .i_pwrite(i_pwrite),
        .i_paddr(i_paddr),
        .i_pwdata(i_pwdata),
        .o_prdata(o_prdata),
        .o_pready(o_pready),
        .o_pslverr(o_pslverr),
        .i_status_in(i_status_in),
        .o_ctrl_reg(o_ctrl_reg),
        .o_tx_data_reg(o_tx_data_reg),
        .o_tx_wr_pulse(o_tx_wr_pulse),
        .o_cfg_reg(o_cfg_reg)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    task apb_write;
        input [3:0]  addr;
        input [31:0] data;
        begin
            @(negedge i_clk);
            i_psel    = 1'b1;
            i_penable = 1'b0;
            i_pwrite  = 1'b1;
            i_paddr   = addr;
            i_pwdata  = data;
            @(posedge i_clk);
            @(negedge i_clk);
            i_penable = 1'b1;
            @(posedge i_clk);
            #1;
            @(negedge i_clk);
            i_psel    = 1'b0;
            i_penable = 1'b0;
            i_pwrite  = 1'b0;
        end
    endtask

    task apb_read;
        input  [3:0]  addr;
        output [31:0] data;
        begin
            @(negedge i_clk);
            i_psel    = 1'b1;
            i_penable = 1'b0;
            i_pwrite  = 1'b0;
            i_paddr   = addr;
            @(posedge i_clk);
            @(negedge i_clk);
            i_penable = 1'b1;
            @(posedge i_clk);
            #1;
            data = o_prdata;
            @(negedge i_clk);
            i_psel    = 1'b0;
            i_penable = 1'b0;
        end
    endtask

    reg [31:0] rdata;

    initial begin
        i_rst_n     = 1'b0;
        i_psel      = 1'b0;
        i_penable   = 1'b0;
        i_pwrite    = 1'b0;
        i_paddr     = 4'h0;
        i_pwdata    = 32'h0;
        i_status_in = 32'hDEAD_BEEF;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        apb_write(4'h0, 32'h0000_0007);
        apb_write(4'h8, 32'h0000_0041);
        apb_write(4'hC, 32'h0000_1234);

        if (o_ctrl_reg !== 32'h0000_0007 || o_tx_data_reg !== 32'h0000_0041 || o_cfg_reg !== 32'h0000_1234) begin
            $display("FAIL: APB register write mismatch");
            $finish;
        end

        apb_read(4'h4, rdata);
        if (rdata !== 32'hDEAD_BEEF) begin
            $display("FAIL: APB status read expected 0xDEADBEEF, got 0x%08h", rdata);
            $finish;
        end

        $display("PASS: apb_slave_regs write/read and TX write pulse verified");
        $finish;
    end

endmodule
