// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterized combinational priority encoder (MSB-first by
//                default) returning the highest-priority active bit index
//                and a valid flag.
// =========================================================================

module priority_encoder #(
    parameter WIDTH     = 8,
    parameter IDX_WIDTH = 3,
    parameter MSB_FIRST = 1
) (
    input  wire [WIDTH-1:0]     i_req,
    output reg                  o_valid,
    output reg  [IDX_WIDTH-1:0] o_index
);

    integer idx;

    always @(*) begin
        o_valid = 1'b0;
        o_index = {IDX_WIDTH{1'b0}};
        if (MSB_FIRST != 0) begin
            for (idx = 0; idx < WIDTH; idx = idx + 1) begin
                if (i_req[idx]) begin
                    o_valid = 1'b1;
                    o_index = idx[IDX_WIDTH-1:0];
                end
            end
        end else begin
            for (idx = WIDTH - 1; idx >= 0; idx = idx - 1) begin
                if (i_req[idx]) begin
                    o_valid = 1'b1;
                    o_index = idx[IDX_WIDTH-1:0];
                end
            end
        end
    end

endmodule
