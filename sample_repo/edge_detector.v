// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Single-cycle rising, falling, and any-edge pulse detector
//                for synchronous digital inputs.
// =========================================================================

module edge_detector #(
    parameter WIDTH     = 1,
    parameter RESET_VAL = 0
) (
    input  wire             i_clk,
    input  wire             i_rst_n,
    input  wire [WIDTH-1:0] i_sig,
    output wire [WIDTH-1:0] o_rise_pulse,
    output wire [WIDTH-1:0] o_fall_pulse,
    output wire [WIDTH-1:0] o_any_pulse
);

    reg [WIDTH-1:0] sig_prev_q;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            sig_prev_q <= RESET_VAL[WIDTH-1:0];
        end else begin
            sig_prev_q <= i_sig;
        end
    end

    assign o_rise_pulse = i_sig & ~sig_prev_q;
    assign o_fall_pulse = ~i_sig & sig_prev_q;
    assign o_any_pulse  = i_sig ^ sig_prev_q;

endmodule
