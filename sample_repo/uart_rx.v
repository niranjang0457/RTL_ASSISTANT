// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable 8N1 UART Receiver with 16x oversampling
//                baud tick input and framing error detection.
// =========================================================================

module uart_rx #(
    parameter DATA_WIDTH = 8,
    parameter OVERSAMPLE = 16
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_baud_tick_16x,
    input  wire                  i_rx_serial,
    output reg  [DATA_WIDTH-1:0] o_rx_data,
    output reg                   o_rx_valid,
    output reg                   o_frame_err
);

    localparam [1:0] ST_IDLE  = 2'd0;
    localparam [1:0] ST_START = 2'd1;
    localparam [1:0] ST_DATA  = 2'd2;
    localparam [1:0] ST_STOP  = 2'd3;

    localparam integer MID_TICK  = (OVERSAMPLE / 2) - 1;
    localparam integer FULL_TICK = OVERSAMPLE - 1;

    reg [1:0]            state_q;
    reg [1:0]            state_d;
    reg [3:0]            tick_cnt_q;
    reg [3:0]            tick_cnt_d;
    reg [3:0]            bit_idx_q;
    reg [3:0]            bit_idx_d;
    reg [DATA_WIDTH-1:0] shift_q;
    reg [DATA_WIDTH-1:0] shift_d;
    reg                  rx_sync1_q;
    reg                  rx_sync2_q;
    reg [DATA_WIDTH-1:0] rx_data_d;
    reg                  rx_valid_d;
    reg                  frame_err_d;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            rx_sync1_q <= 1'b1;
            rx_sync2_q <= 1'b1;
        end else begin
            rx_sync1_q <= i_rx_serial;
            rx_sync2_q <= rx_sync1_q;
        end
    end

    always @(*) begin
        state_d     = state_q;
        tick_cnt_d  = tick_cnt_q;
        bit_idx_d   = bit_idx_q;
        shift_d     = shift_q;
        rx_data_d   = o_rx_data;
        rx_valid_d  = 1'b0;
        frame_err_d = 1'b0;

        case (state_q)
            ST_IDLE: begin
                tick_cnt_d = 4'd0;
                bit_idx_d  = 4'd0;
                if (!rx_sync2_q) begin
                    state_d = ST_START;
                end
            end

            ST_START: begin
                if (i_baud_tick_16x) begin
                    if (tick_cnt_q == MID_TICK[3:0]) begin
                        tick_cnt_d = 4'd0;
                        if (!rx_sync2_q) begin
                            state_d = ST_DATA;
                        end else begin
                            state_d = ST_IDLE;
                        end
                    end else begin
                        tick_cnt_d = tick_cnt_q + 4'd1;
                    end
                end
            end

            ST_DATA: begin
                if (i_baud_tick_16x) begin
                    if (tick_cnt_q == FULL_TICK[3:0]) begin
                        tick_cnt_d = 4'd0;
                        shift_d    = {rx_sync2_q, shift_q[DATA_WIDTH-1:1]};
                        if (bit_idx_q == (DATA_WIDTH - 1)) begin
                            state_d = ST_STOP;
                        end else begin
                            bit_idx_d = bit_idx_q + 4'd1;
                        end
                    end else begin
                        tick_cnt_d = tick_cnt_q + 4'd1;
                    end
                end
            end

            ST_STOP: begin
                if (i_baud_tick_16x) begin
                    if (tick_cnt_q == FULL_TICK[3:0]) begin
                        state_d     = ST_IDLE;
                        rx_data_d   = shift_q;
                        rx_valid_d  = rx_sync2_q;
                        frame_err_d = ~rx_sync2_q;
                    end else begin
                        tick_cnt_d = tick_cnt_q + 4'd1;
                    end
                end
            end

            default: begin
                state_d = ST_IDLE;
            end
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q     <= ST_IDLE;
            tick_cnt_q  <= 4'd0;
            bit_idx_q   <= 4'd0;
            shift_q     <= {DATA_WIDTH{1'b0}};
            o_rx_data   <= {DATA_WIDTH{1'b0}};
            o_rx_valid  <= 1'b0;
            o_frame_err <= 1'b0;
        end else begin
            state_q     <= state_d;
            tick_cnt_q  <= tick_cnt_d;
            bit_idx_q   <= bit_idx_d;
            shift_q     <= shift_d;
            o_rx_data   <= rx_data_d;
            o_rx_valid  <= rx_valid_d;
            o_frame_err <= frame_err_d;
        end
    end

endmodule
