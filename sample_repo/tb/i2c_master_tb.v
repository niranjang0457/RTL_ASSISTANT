// =========================================================================
// Self-checking Verilog-2001 testbench for i2c_master
// =========================================================================
`timescale 1ns/1ps

module i2c_master_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_start_cmd;
    reg        i_stop_cmd;
    reg        i_rw_cmd;
    reg  [7:0] i_tx_data;
    reg        i_ack_in;
    reg        i_sda_in;
    wire [7:0] o_rx_data;
    wire       o_ack_err;
    wire       o_scl;
    wire       o_sda_out;
    wire       o_sda_oe;
    wire       o_busy;
    wire       o_done;

    reg [7:0]  captured_tx;
    integer    scl_edges;
    integer    cycles;

    i2c_master #(
        .CLK_DIV(8)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_start_cmd(i_start_cmd),
        .i_stop_cmd(i_stop_cmd),
        .i_rw_cmd(i_rw_cmd),
        .i_tx_data(i_tx_data),
        .i_ack_in(i_ack_in),
        .i_sda_in(i_sda_in),
        .o_rx_data(o_rx_data),
        .o_ack_err(o_ack_err),
        .o_scl(o_scl),
        .o_sda_out(o_sda_out),
        .o_sda_oe(o_sda_oe),
        .o_busy(o_busy),
        .o_done(o_done)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n     = 1'b0;
        i_start_cmd = 1'b0;
        i_stop_cmd  = 1'b0;
        i_rw_cmd    = 1'b1;
        i_tx_data   = 8'h00;
        i_ack_in    = 1'b0;
        i_sda_in    = 1'b0; // Slave pulls SDA low for ACK
        captured_tx = 8'h00;
        scl_edges   = 0;

        @(posedge i_clk);
        @(posedge i_clk);
        if (o_scl !== 1'b1 || o_busy !== 1'b0) begin
            $display("FAIL: reset idle state invalid");
            $finish;
        end

        i_rst_n = 1'b1;
        @(negedge i_clk);
        i_tx_data   = 8'hA3;
        i_rw_cmd    = 1'b1;
        i_stop_cmd  = 1'b1;
        i_start_cmd = 1'b1;
        @(posedge i_clk);
        @(negedge i_clk);
        i_start_cmd = 1'b0;

        cycles = 0;
        while (!o_done && cycles < 500) begin
            @(posedge o_scl or posedge o_done);
            if (!o_done && scl_edges < 8) begin
                captured_tx = {captured_tx[6:0], o_sda_out};
                scl_edges   = scl_edges + 1;
            end
            cycles = cycles + 1;
        end

        if (!o_done) begin
            $display("FAIL: i2c_master did not assert o_done");
            $finish;
        end
        if (o_ack_err !== 1'b0) begin
            $display("FAIL: unexpected ACK error");
            $finish;
        end
        if (captured_tx !== 8'hA3) begin
            $display("FAIL: expected 0xA3 on SDA, captured 0x%02h", captured_tx);
            $finish;
        end

        $display("PASS: i2c_master transmitted 0x%02h with clean ACK and STOP", captured_tx);
        $finish;
    end

endmodule
