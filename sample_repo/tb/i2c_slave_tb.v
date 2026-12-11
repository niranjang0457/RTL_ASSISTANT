// =========================================================================
// Self-checking Verilog-2001 testbench for i2c_slave
// =========================================================================
`timescale 1ns/1ps

module i2c_slave_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_scl;
    reg        i_sda_in;
    wire       o_sda_out;
    wire       o_sda_oe;
    reg  [7:0] i_tx_data;
    wire [7:0] o_rx_data;
    wire       o_rx_valid;

    reg saw_valid;

    i2c_slave #(.SLAVE_ADDR(7'h42)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_scl(i_scl),
        .i_sda_in(i_sda_in),
        .o_sda_out(o_sda_out),
        .o_sda_oe(o_sda_oe),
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

    task send_bit;
        input bit_val;
        begin
            i_sda_in = bit_val;
            repeat (6) @(posedge i_clk);
            i_scl = 1'b1;
            repeat (6) @(posedge i_clk);
            i_scl = 1'b0;
            repeat (6) @(posedge i_clk);
        end
    endtask

    task send_byte_and_check_ack;
        input [7:0] data_val;
        integer idx;
        begin
            for (idx = 7; idx >= 0; idx = idx - 1) begin
                send_bit(data_val[idx]);
            end
            // 9th clock for ACK
            i_sda_in = 1'b1;
            repeat (6) @(posedge i_clk);
            i_scl = 1'b1;
            repeat (6) @(posedge i_clk);
            if (!o_sda_oe || o_sda_out !== 1'b0) begin
                $display("FAIL: i2c_slave did not ACK byte 0x%02h", data_val);
                $finish;
            end
            i_scl = 1'b0;
            repeat (6) @(posedge i_clk);
        end
    endtask

    initial begin
        i_rst_n   = 1'b0;
        i_scl     = 1'b1;
        i_sda_in  = 1'b1;
        i_tx_data = 8'h00;
        saw_valid = 1'b0;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;
        repeat (6) @(posedge i_clk);

        // START condition
        i_sda_in = 1'b0;
        repeat (6) @(posedge i_clk);
        i_scl = 1'b0;
        repeat (6) @(posedge i_clk);

        // Address 0x42 + Write(0) = 0x84
        send_byte_and_check_ack({7'h42, 1'b0});
        // Data byte 0xD7
        send_byte_and_check_ack(8'hD7);

        // STOP condition
        i_sda_in = 1'b0;
        repeat (6) @(posedge i_clk);
        i_scl = 1'b1;
        repeat (6) @(posedge i_clk);
        i_sda_in = 1'b1;
        repeat (6) @(posedge i_clk);

        if (!saw_valid || o_rx_data !== 8'hD7) begin
            $display("FAIL: i2c_slave expected 0xD7, got 0x%02h", o_rx_data);
            $finish;
        end

        $display("PASS: i2c_slave address match, ACK, and RX=0x%02h verified", o_rx_data);
        $finish;
    end

endmodule
