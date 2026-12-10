// =========================================================================
// Self-checking Verilog-2001 testbench for arbiter_rr
// =========================================================================
`timescale 1ns/1ps

module arbiter_rr_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg  [3:0] i_req;
    wire [3:0] o_gnt;

    reg  [3:0] seen_gnt;
    integer    cyc;

    arbiter_rr #(.NUM_REQ(4)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_req(i_req),
        .o_gnt(o_gnt)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n  = 1'b0;
        i_req    = 4'b0000;
        seen_gnt = 4'b0000;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        @(negedge i_clk);
        i_req = 4'b1111;

        for (cyc = 0; cyc < 4; cyc = cyc + 1) begin
            @(posedge i_clk);
            #1;
            if ((o_gnt & (o_gnt - 4'd1)) !== 4'b0000 || o_gnt === 4'b0000) begin
                $display("FAIL: grant not one-hot: %b", o_gnt);
                $finish;
            end
            seen_gnt = seen_gnt | o_gnt;
        end

        if (seen_gnt !== 4'b1111) begin
            $display("FAIL: round-robin did not grant all 4 requesters: %b", seen_gnt);
            $finish;
        end

        $display("PASS: arbiter_rr_tb");
        $finish;
    end

endmodule
