// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterized multi-stage flip-flop synchronizer for
//                single-bit or Gray-coded clock-domain crossing (CDC).
// =========================================================================

module sync_2ff #(
    parameter WIDTH  = 1,
    parameter STAGES = 2
) (
    input  wire             i_clk,
    input  wire             i_rst_n,
    input  wire [WIDTH-1:0] i_async_data,
    output wire [WIDTH-1:0] o_sync_data
);

    localparam integer NUM_STAGES = (STAGES >= 2) ? STAGES : 2;

    reg [WIDTH-1:0] sync_pipe_q [0:NUM_STAGES-1];
    integer         stage_idx;

    assign o_sync_data = sync_pipe_q[NUM_STAGES-1];

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            for (stage_idx = 0; stage_idx < NUM_STAGES; stage_idx = stage_idx + 1) begin
                sync_pipe_q[stage_idx] <= {WIDTH{1'b0}};
            end
        end else begin
            sync_pipe_q[0] <= i_async_data;
            for (stage_idx = 1; stage_idx < NUM_STAGES; stage_idx = stage_idx + 1) begin
                sync_pipe_q[stage_idx] <= sync_pipe_q[stage_idx - 1];
            end
        end
    end

endmodule
