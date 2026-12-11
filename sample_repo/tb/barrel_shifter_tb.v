// =========================================================================
// Self-checking Verilog-2001 testbench for barrel_shifter
// =========================================================================
`timescale 1ns/1ps

module barrel_shifter_tb;

    reg  [31:0] i_data;
    reg  [4:0]  i_shamt;
    reg  [1:0]  i_mode;
    wire [31:0] o_data;

    barrel_shifter #(
        .WIDTH(32),
        .SHAMT_BITS(5)
    ) dut (
        .i_data(i_data),
        .i_shamt(i_shamt),
        .i_mode(i_mode),
        .o_data(o_data)
    );

    initial begin
        i_data  = 32'h8000_00F0;
        i_shamt = 5'd4;
        i_mode  = 2'b00; // SLL
        #1;
        if (o_data !== 32'h0000_0F00) begin
            $display("FAIL: SLL expected 0x00000F00, got 0x%08h", o_data);
            $finish;
        end

        i_mode = 2'b01; // SRL
        #1;
        if (o_data !== 32'h0800_000F) begin
            $display("FAIL: SRL expected 0x0800000F, got 0x%08h", o_data);
            $finish;
        end

        i_mode = 2'b10; // SRA (sign-extended)
        #1;
        if (o_data !== 32'hF800_000F) begin
            $display("FAIL: SRA expected 0xF800000F, got 0x%08h", o_data);
            $finish;
        end

        i_mode = 2'b11; // default passthrough
        #1;
        if (o_data !== i_data) begin
            $display("FAIL: default passthrough mismatch");
            $finish;
        end

        $display("PASS: barrel_shifter verified SLL, SRL, SRA, and default");
        $finish;
    end

endmodule
