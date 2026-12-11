// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable fixed-priority arbiter (bit 0 highest) with
//                request mask input and registered grant outputs.
// =========================================================================

module arbiter_fixed #(
    parameter NUM_REQ = 4
) (
    input  wire               i_clk,
    input  wire               i_rst_n,
    input  wire [NUM_REQ-1:0] i_req,
    input  wire [NUM_REQ-1:0] i_mask,
    output reg  [NUM_REQ-1:0] o_gnt,
    output wire               o_gnt_valid
);

    wire [NUM_REQ-1:0] masked_req = i_req & ~i_mask;
    reg  [NUM_REQ-1:0] gnt_d;
    integer            idx;
    reg                found;

    always @(*) begin
        gnt_d = {NUM_REQ{1'b0}};
        found = 1'b0;
        for (idx = 0; idx < NUM_REQ; idx = idx + 1) begin
            if (!found && masked_req[idx]) begin
                gnt_d[idx] = 1'b1;
                found      = 1'b1;
            end
        end
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_gnt <= {NUM_REQ{1'b0}};
        end else begin
            o_gnt <= gnt_d;
        end
    end

    assign o_gnt_valid = |o_gnt;

endmodule
