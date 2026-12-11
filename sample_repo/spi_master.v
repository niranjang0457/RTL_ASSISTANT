// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Configurable SPI Master (Mode 0: CPOL=0, CPHA=0) with
//                programmable clock divider and chip-select control.
// =========================================================================

module spi_master #(
    parameter DATA_WIDTH = 8,
    parameter CLK_DIV    = 4
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_start,
    input  wire [DATA_WIDTH-1:0] i_tx_data,
    input  wire                  i_miso,
    output reg  [DATA_WIDTH-1:0] o_rx_data,
    output reg                   o_sclk,
    output reg                   o_mosi,
    output reg                   o_cs_n,
    output wire                  o_busy,
    output reg                   o_done
);

    localparam [1:0] ST_IDLE     = 2'd0;
    localparam [1:0] ST_ASSERT   = 2'd1;
    localparam [1:0] ST_TRANSFER = 2'd2;
    localparam [1:0] ST_FINISH   = 2'd3;

    localparam integer HALF_DIV = (CLK_DIV > 1) ? (CLK_DIV / 2) : 1;

    reg [1:0]            state_q;
    reg [1:0]            state_d;
    reg [DATA_WIDTH-1:0] tx_shift_q;
    reg [DATA_WIDTH-1:0] tx_shift_d;
    reg [DATA_WIDTH-1:0] rx_shift_q;
    reg [DATA_WIDTH-1:0] rx_shift_d;
    reg [7:0]            div_cnt_q;
    reg [7:0]            div_cnt_d;
    reg [4:0]            bit_cnt_q;
    reg [4:0]            bit_cnt_d;
    reg                  sclk_d;
    reg                  mosi_d;
    reg                  cs_n_d;
    reg                  done_d;
    reg [DATA_WIDTH-1:0] rx_data_d;

    localparam [7:0] HALF_DIV_MAX  = HALF_DIV[7:0] - 8'd1;
    localparam [4:0] DATA_BITS_MAX = DATA_WIDTH[4:0] - 5'd1;
    assign o_busy = (state_q != ST_IDLE);

    always @(*) begin
        state_d    = state_q;
        tx_shift_d = tx_shift_q;
        rx_shift_d = rx_shift_q;
        div_cnt_d  = div_cnt_q;
        bit_cnt_d  = bit_cnt_q;
        sclk_d     = o_sclk;
        mosi_d     = o_mosi;
        cs_n_d     = o_cs_n;
        done_d     = 1'b0;
        rx_data_d  = o_rx_data;

        case (state_q)
            ST_IDLE: begin
                sclk_d    = 1'b0;
                cs_n_d    = 1'b1;
                div_cnt_d = 8'd0;
                bit_cnt_d = 5'd0;
                if (i_start) begin
                    tx_shift_d = i_tx_data;
                    rx_shift_d = {DATA_WIDTH{1'b0}};
                    cs_n_d     = 1'b0;
                    mosi_d     = i_tx_data[DATA_WIDTH-1];
                    state_d    = ST_ASSERT;
                end
            end

            ST_ASSERT: begin
                if (div_cnt_q == HALF_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    state_d   = ST_TRANSFER;
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_TRANSFER: begin
                if (div_cnt_q == HALF_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    if (!o_sclk) begin
                        // Rising edge of SCLK: sample MISO
                        sclk_d     = 1'b1;
                        rx_shift_d = {rx_shift_q[DATA_WIDTH-2:0], i_miso};
                    end else begin
                        // Falling edge of SCLK: shift out next MOSI bit
                        sclk_d = 1'b0;
                        if (bit_cnt_q == DATA_BITS_MAX) begin
                            state_d = ST_FINISH;
                        end else begin
                            bit_cnt_d  = bit_cnt_q + 5'd1;
                            tx_shift_d = {tx_shift_q[DATA_WIDTH-2:0], 1'b0};
                            mosi_d     = tx_shift_q[DATA_WIDTH-2];
                        end
                    end
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_FINISH: begin
                sclk_d    = 1'b0;
                cs_n_d    = 1'b1;
                rx_data_d = rx_shift_q;
                done_d    = 1'b1;
                state_d   = ST_IDLE;
            end

            default: begin
                state_d = ST_IDLE;
            end
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q    <= ST_IDLE;
            tx_shift_q <= {DATA_WIDTH{1'b0}};
            rx_shift_q <= {DATA_WIDTH{1'b0}};
            div_cnt_q  <= 8'd0;
            bit_cnt_q  <= 5'd0;
            o_sclk     <= 1'b0;
            o_mosi     <= 1'b0;
            o_cs_n     <= 1'b1;
            o_done     <= 1'b0;
            o_rx_data  <= {DATA_WIDTH{1'b0}};
        end else begin
            state_q    <= state_d;
            tx_shift_q <= tx_shift_d;
            rx_shift_q <= rx_shift_d;
            div_cnt_q  <= div_cnt_d;
            bit_cnt_q  <= bit_cnt_d;
            o_sclk     <= sclk_d;
            o_mosi     <= mosi_d;
            o_cs_n     <= cs_n_d;
            o_done     <= done_d;
            o_rx_data  <= rx_data_d;
        end
    end

endmodule
