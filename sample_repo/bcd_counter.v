// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synchronous single-digit (0-9) BCD decade counter with
//                enable, clear, parallel load, and ripple carry-out.
// =========================================================================

module bcd_counter (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_clear,
    input  wire       i_load,
    input  wire [3:0] i_load_val,
    input  wire       i_en,
    output reg  [3:0] o_bcd,
    output wire       o_carry
);

    assign o_carry = i_en && (o_bcd == 4'd9);

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_bcd <= 4'd0;
        end else if (i_clear) begin
            o_bcd <= 4'd0;
        end else if (i_load) begin
            o_bcd <= (i_load_val <= 4'd9) ? i_load_val : 4'd9;
        end else if (i_en) begin
            if (o_bcd == 4'd9) begin
                o_bcd <= 4'd0;
            end else begin
                o_bcd <= o_bcd + 4'd1;
            end
        end
    end

endmodule
