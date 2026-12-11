// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Stereo I2S audio serial transmitter generating BCLK,
//                LRCLK, and SDATA with ready/valid sample handshake.
// =========================================================================

module i2s_tx #(
    parameter DATA_WIDTH = 16,
    parameter BCLK_DIV   = 2
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_valid,
    input  wire [DATA_WIDTH-1:0] i_left_data,
    input  wire [DATA_WIDTH-1:0] i_right_data,
    output reg                   o_ready,
    output reg                   o_bclk,
    output reg                   o_lrclk,
    output reg                   o_sdata
);

    localparam [7:0] BCLK_DIV_MAX = BCLK_DIV[7:0] - 8'd1;
    localparam [5:0] BIT_MAX      = DATA_WIDTH[5:0] - 6'd1;

    reg [7:0]            div_cnt_q;
    reg [5:0]            bit_cnt_q;
    reg                  chan_q;       // 0 = left, 1 = right
    reg [DATA_WIDTH-1:0] shift_q;
    reg [DATA_WIDTH-1:0] right_hold_q;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            div_cnt_q    <= 8'd0;
            bit_cnt_q    <= 6'd0;
            chan_q       <= 1'b0;
            shift_q      <= {DATA_WIDTH{1'b0}};
            right_hold_q <= {DATA_WIDTH{1'b0}};
            o_bclk       <= 1'b0;
            o_lrclk      <= 1'b0;
            o_sdata      <= 1'b0;
            o_ready      <= 1'b1;
        end else begin
            if (o_ready && i_valid) begin
                shift_q      <= i_left_data;
                right_hold_q <= i_right_data;
                o_ready      <= 1'b0;
                bit_cnt_q    <= 6'd0;
                chan_q       <= 1'b0;
                o_lrclk      <= 1'b0;
                o_sdata      <= i_left_data[DATA_WIDTH-1];
            end else if (!o_ready) begin
                if (div_cnt_q == BCLK_DIV_MAX) begin
                    div_cnt_q <= 8'd0;
                    o_bclk    <= ~o_bclk;
                    if (o_bclk) begin
                        // Falling edge of BCLK: advance bit / channel
                        if (bit_cnt_q == BIT_MAX) begin
                            bit_cnt_q <= 6'd0;
                            if (!chan_q) begin
                                chan_q  <= 1'b1;
                                o_lrclk <= 1'b1;
                                shift_q <= right_hold_q;
                                o_sdata <= right_hold_q[DATA_WIDTH-1];
                            end else begin
                                chan_q  <= 1'b0;
                                o_lrclk <= 1'b0;
                                o_ready <= 1'b1;
                                o_sdata <= 1'b0;
                            end
                        end else begin
                            bit_cnt_q <= bit_cnt_q + 6'd1;
                            shift_q   <= {shift_q[DATA_WIDTH-2:0], 1'b0};
                            o_sdata   <= shift_q[DATA_WIDTH-2];
                        end
                    end
                end else begin
                    div_cnt_q <= div_cnt_q + 8'd1;
                end
            end else begin
                o_bclk    <= 1'b0;
                div_cnt_q <= 8'd0;
            end
        end
    end

endmodule
