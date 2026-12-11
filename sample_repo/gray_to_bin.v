// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable Gray-code-to-binary converter using a
//                registered XOR-prefix reduction tree.
// =========================================================================

module gray_to_bin #(
    parameter WIDTH = 4
) (
    input  wire             i_clk,
    input  wire             i_rst_n,
    input  wire [WIDTH-1:0] i_gray,
    output reg  [WIDTH-1:0] o_bin
);

    reg [WIDTH-1:0] bin_comb;
    integer         idx;

    always @(*) begin
        bin_comb[WIDTH-1] = i_gray[WIDTH-1];
        for (idx = WIDTH - 2; idx >= 0; idx = idx - 1) begin
            bin_comb[idx] = bin_comb[idx + 1] ^ i_gray[idx];
        end
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_bin <= {WIDTH{1'b0}};
        end else begin
            o_bin <= bin_comb;
        end
    end

endmodule
