// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Asynchronous-assert, synchronous-deassert reset bridge
//                producing a glitch-free active-low reset in the target clock domain.
// =========================================================================

module reset_sync #(
    parameter STAGES = 2
) (
    input  wire i_clk,
    input  wire i_async_rst_n,
    output wire o_sync_rst_n
);

    localparam integer NUM_STAGES = (STAGES >= 2) ? STAGES : 2;

    reg [NUM_STAGES-1:0] rst_pipe_q;

    assign o_sync_rst_n = rst_pipe_q[NUM_STAGES-1];

    always @(posedge i_clk or negedge i_async_rst_n) begin
        if (!i_async_rst_n) begin
            rst_pipe_q <= {NUM_STAGES{1'b0}};
        end else begin
            rst_pipe_q <= {rst_pipe_q[NUM_STAGES-2:0], 1'b1};
        end
    end

endmodule
