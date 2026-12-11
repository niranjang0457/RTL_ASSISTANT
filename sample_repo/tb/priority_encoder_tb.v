// =========================================================================
// Self-checking Verilog-2001 testbench for priority_encoder
// =========================================================================
`timescale 1ns/1ps

module priority_encoder_tb;

    reg  [7:0] i_req;
    wire       o_valid_msb;
    wire [2:0] o_index_msb;
    wire       o_valid_lsb;
    wire [2:0] o_index_lsb;

    priority_encoder #(
        .WIDTH(8),
        .IDX_WIDTH(3),
        .MSB_FIRST(1)
    ) dut_msb (
        .i_req(i_req),
        .o_valid(o_valid_msb),
        .o_index(o_index_msb)
    );

    priority_encoder #(
        .WIDTH(8),
        .IDX_WIDTH(3),
        .MSB_FIRST(0)
    ) dut_lsb (
        .i_req(i_req),
        .o_valid(o_valid_lsb),
        .o_index(o_index_lsb)
    );

    initial begin
        i_req = 8'b0000_0000;
        #1;
        if (o_valid_msb !== 1'b0 || o_valid_lsb !== 1'b0) begin
            $display("FAIL: expected o_valid=0 when i_req=0");
            $finish;
        end

        i_req = 8'b0010_1100; // active bits: 5, 3, 2
        #1;
        if (o_valid_msb !== 1'b1 || o_index_msb !== 3'd5) begin
            $display("FAIL: MSB-first expected index 5, got %0d", o_index_msb);
            $finish;
        end
        if (o_valid_lsb !== 1'b1 || o_index_lsb !== 3'd2) begin
            $display("FAIL: LSB-first expected index 2, got %0d", o_index_lsb);
            $finish;
        end

        i_req = 8'b1000_0001;
        #1;
        if (o_index_msb !== 3'd7 || o_index_lsb !== 3'd0) begin
            $display("FAIL: corner bits mismatch msb=%0d lsb=%0d", o_index_msb, o_index_lsb);
            $finish;
        end

        $display("PASS: priority_encoder verified MSB-first and LSB-first modes");
        $finish;
    end

endmodule
