// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : 16-bit maximal-length Fibonacci LFSR pseudo-random
//                sequence generator with synchronous seed load and enable.
// =========================================================================

module lfsr_prng #(
    parameter WIDTH = 16,
    parameter [WIDTH-1:0] DEFAULT_SEED = 16'hACE1
) (
    input  wire             i_clk,
    input  wire             i_rst_n,
    input  wire             i_en,
    input  wire             i_load,
    input  wire [WIDTH-1:0] i_seed,
    output wire [WIDTH-1:0] o_data
);

    reg  [WIDTH-1:0] lfsr_q;
    wire             feedback_bit;

    // Maximal-length 16-bit taps: x^16 + x^14 + x^13 + x^11 + 1
    assign feedback_bit = lfsr_q[15] ^ lfsr_q[13] ^ lfsr_q[12] ^ lfsr_q[10];
    assign o_data       = lfsr_q;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            lfsr_q <= DEFAULT_SEED;
        end else if (i_load) begin
            lfsr_q <= (i_seed == {WIDTH{1'b0}}) ? DEFAULT_SEED : i_seed;
        end else if (i_en) begin
            lfsr_q <= {lfsr_q[WIDTH-2:0], feedback_bit};
        end
    end

endmodule
