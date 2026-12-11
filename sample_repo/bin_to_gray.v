// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable binary-to-Gray code converter with
//                optional registered output stage.
// =========================================================================

module bin_to_gray #(
    parameter WIDTH = 4
) (
    input  wire             i_clk,
    input  wire             i_rst_n,
    input  wire [WIDTH-1:0] i_bin,
    output reg  [WIDTH-1:0] o_gray
);

    wire [WIDTH-1:0] gray_comb;
    assign gray_comb = i_bin ^ (i_bin >> 1);

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_gray <= {WIDTH{1'b0}};
        end else begin
            o_gray <= gray_comb;
        end
    end

endmodule
