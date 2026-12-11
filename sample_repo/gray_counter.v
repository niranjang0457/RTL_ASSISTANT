// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable binary and Gray-code up-counter for
//                clock-domain crossing (CDC) pointer generation.
// =========================================================================

module gray_counter #(
    parameter WIDTH = 4
) (
    input  wire             i_clk,
    input  wire             i_rst_n,
    input  wire             i_inc,
    output reg  [WIDTH-1:0] o_bin_count,
    output reg  [WIDTH-1:0] o_gray_count
);

    wire [WIDTH-1:0] bin_next  = o_bin_count + {{(WIDTH-1){1'b0}}, i_inc};
    wire [WIDTH-1:0] gray_next = (bin_next >> 1) ^ bin_next;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_bin_count  <= {WIDTH{1'b0}};
            o_gray_count <= {WIDTH{1'b0}};
        end else begin
            o_bin_count  <= bin_next;
            o_gray_count <= gray_next;
        end
    end

endmodule
