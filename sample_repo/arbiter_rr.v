// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterized Round-Robin Arbiter with rotating priority
//                pointer and single-cycle grant output.
// =========================================================================

module arbiter_rr #(
    parameter NUM_REQ = 4
) (
    input  wire               i_clk,
    input  wire               i_rst_n,
    input  wire [NUM_REQ-1:0] i_req,
    output reg  [NUM_REQ-1:0] o_gnt
);

    reg [NUM_REQ-1:0] ptr_q;
    reg [NUM_REQ-1:0] ptr_d;
    reg [NUM_REQ-1:0] gnt_d;

    integer           idx;
    reg               found;
    reg [NUM_REQ-1:0] mask_req;
    reg [NUM_REQ-1:0] raw_gnt;

    always @(*) begin
        gnt_d    = {NUM_REQ{1'b0}};
        ptr_d    = ptr_q;
        found    = 1'b0;
        mask_req = {NUM_REQ{1'b0}};
        raw_gnt  = {NUM_REQ{1'b0}};

        // Scan starting from current priority pointer
        for (idx = 0; idx < NUM_REQ; idx = idx + 1) begin
            if (!found) begin
                if (ptr_q[idx]) begin
                    found = 1'b1;
                end
            end
            if (found) begin
                mask_req[idx] = i_req[idx];
            end
        end

        if (|mask_req) begin
            raw_gnt = mask_req & (~mask_req + {{(NUM_REQ-1){1'b0}}, 1'b1});
        end else if (|i_req) begin
            raw_gnt = i_req & (~i_req + {{(NUM_REQ-1){1'b0}}, 1'b1});
        end

        gnt_d = raw_gnt;
        if (|raw_gnt) begin
            ptr_d = {raw_gnt[NUM_REQ-2:0], raw_gnt[NUM_REQ-1]};
        end
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            ptr_q <= {{(NUM_REQ-1){1'b0}}, 1'b1};
            o_gnt <= {NUM_REQ{1'b0}};
        end else begin
            ptr_q <= ptr_d;
            o_gnt <= gnt_d;
        end
    end

endmodule
