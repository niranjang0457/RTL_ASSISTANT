// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterized programmable integer clock divider producing
//                a ~50% duty-cycle divided clock and a single-cycle tick
//                strobe on rising edges.
// =========================================================================

module clk_divider #(
    parameter DIV_WIDTH   = 16,
    parameter DEFAULT_DIV = 4
) (
    input  wire                 i_clk,
    input  wire                 i_rst_n,
    input  wire                 i_en,
    input  wire [DIV_WIDTH-1:0] i_div,
    output reg                  o_clk_div,
    output reg                  o_tick
);

    reg  [DIV_WIDTH-1:0] cnt_q;
    wire [DIV_WIDTH-1:0] eff_div;
    wire [DIV_WIDTH-1:0] half_div;

    assign eff_div  = (i_div < {{(DIV_WIDTH-2){1'b0}}, 2'd2})
                    ? DEFAULT_DIV[DIV_WIDTH-1:0]
                    : i_div;
    assign half_div = eff_div >> 1;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            cnt_q     <= {DIV_WIDTH{1'b0}};
            o_clk_div <= 1'b0;
            o_tick    <= 1'b0;
        end else if (!i_en) begin
            cnt_q     <= {DIV_WIDTH{1'b0}};
            o_clk_div <= 1'b0;
            o_tick    <= 1'b0;
        end else begin
            o_tick <= 1'b0;
            if (cnt_q >= (eff_div - {{(DIV_WIDTH-1){1'b0}}, 1'b1})) begin
                cnt_q     <= {DIV_WIDTH{1'b0}};
                o_clk_div <= 1'b1;
                o_tick    <= 1'b1;
            end else begin
                cnt_q <= cnt_q + {{(DIV_WIDTH-1){1'b0}}, 1'b1};
                if (cnt_q == (half_div - {{(DIV_WIDTH-1){1'b0}}, 1'b1})) begin
                    o_clk_div <= 1'b0;
                end
            end
        end
    end

endmodule
