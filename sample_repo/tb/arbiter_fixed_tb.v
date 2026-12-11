// =========================================================================
// Self-checking Verilog-2001 testbench for arbiter_fixed
// =========================================================================
`timescale 1ns/1ps

module arbiter_fixed_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg  [3:0] i_req;
    reg  [3:0] i_mask;
    wire [3:0] o_gnt;
    wire       o_gnt_valid;

    arbiter_fixed #(.NUM_REQ(4)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_req(i_req),
        .i_mask(i_mask),
        .o_gnt(o_gnt),
        .o_gnt_valid(o_gnt_valid)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n = 1'b0;
        i_req   = 4'b0000;
        i_mask  = 4'b0000;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        @(negedge i_clk);
        i_req = 4'b1010; // bit 1 has higher priority than bit 3
        @(posedge i_clk); #1;
        if (o_gnt !== 4'b0010 || !o_gnt_valid) begin
            $display("FAIL: expected grant 0010, got %b", o_gnt);
            $finish;
        end

        // Mask bit 1 -> bit 3 should win
        @(negedge i_clk);
        i_mask = 4'b0010;
        @(posedge i_clk); #1;
        if (o_gnt !== 4'b1000 || !o_gnt_valid) begin
            $display("FAIL: expected masked grant 1000, got %b", o_gnt);
            $finish;
        end

        $display("PASS: arbiter_fixed priority and masking verified");
        $finish;
    end

endmodule
