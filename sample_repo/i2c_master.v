// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable I2C Master byte-level controller supporting
//                START, STOP, 8-bit write/read, and ACK/NACK handshaking.
// =========================================================================

module i2c_master #(
    parameter CLK_DIV = 16
) (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_start_cmd,
    input  wire       i_stop_cmd,
    input  wire       i_rw_cmd,     // 1 = transmit byte, 0 = receive byte
    input  wire [7:0] i_tx_data,
    input  wire       i_ack_in,     // ACK bit to send during read (0 = ACK, 1 = NACK)
    input  wire       i_sda_in,
    output reg  [7:0] o_rx_data,
    output reg        o_ack_err,
    output reg        o_scl,
    output reg        o_sda_out,
    output reg        o_sda_oe,
    output wire       o_busy,
    output reg        o_done
);

    localparam [2:0] ST_IDLE     = 3'd0;
    localparam [2:0] ST_START_1  = 3'd1;
    localparam [2:0] ST_START_2  = 3'd2;
    localparam [2:0] ST_BIT_LOW  = 3'd3;
    localparam [2:0] ST_BIT_HIGH = 3'd4;
    localparam [2:0] ST_ACK_LOW  = 3'd5;
    localparam [2:0] ST_ACK_HIGH = 3'd6;
    localparam [2:0] ST_STOP     = 3'd7;

    localparam integer QUARTER_DIV = (CLK_DIV >= 4) ? (CLK_DIV / 4) : 1;

    reg [2:0] state_q;
    reg [2:0] state_d;
    reg [7:0] div_cnt_q;
    reg [7:0] div_cnt_d;
    reg [2:0] bit_cnt_q;
    reg [2:0] bit_cnt_d;
    reg [7:0] shift_q;
    reg [7:0] shift_d;
    reg       rw_q;
    reg       rw_d;
    reg       stop_q;
    reg       stop_d;
    reg       scl_d;
    reg       sda_out_d;
    reg       sda_oe_d;
    reg       ack_err_d;
    reg       done_d;
    reg [7:0] rx_data_d;

    localparam [7:0] QUARTER_DIV_MAX = QUARTER_DIV[7:0] - 8'd1;
    assign o_busy = (state_q != ST_IDLE);

    always @(*) begin
        state_d   = state_q;
        div_cnt_d = div_cnt_q;
        bit_cnt_d = bit_cnt_q;
        shift_d   = shift_q;
        rw_d      = rw_q;
        stop_d    = stop_q;
        scl_d     = o_scl;
        sda_out_d = o_sda_out;
        sda_oe_d  = o_sda_oe;
        ack_err_d = o_ack_err;
        done_d    = 1'b0;
        rx_data_d = o_rx_data;

        case (state_q)
            ST_IDLE: begin
                scl_d     = 1'b1;
                sda_out_d = 1'b1;
                sda_oe_d  = 1'b0;
                div_cnt_d = 8'd0;
                bit_cnt_d = 3'd7;
                if (i_start_cmd) begin
                    shift_d   = i_tx_data;
                    rw_d      = i_rw_cmd;
                    stop_d    = i_stop_cmd;
                    ack_err_d = 1'b0;
                    sda_out_d = 1'b0;
                    sda_oe_d  = 1'b1;
                    state_d   = ST_START_1;
                end
            end

            ST_START_1: begin
                if (div_cnt_q == QUARTER_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    scl_d     = 1'b0;
                    state_d   = ST_START_2;
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_START_2: begin
                if (div_cnt_q == QUARTER_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    if (rw_q) begin
                        sda_oe_d  = 1'b1;
                        sda_out_d = shift_q[7];
                    end else begin
                        sda_oe_d = 1'b0;
                    end
                    state_d = ST_BIT_LOW;
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_BIT_LOW: begin
                if (div_cnt_q == QUARTER_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    scl_d     = 1'b1;
                    state_d   = ST_BIT_HIGH;
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_BIT_HIGH: begin
                if (div_cnt_q == QUARTER_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    scl_d     = 1'b0;
                    if (!rw_q) begin
                        shift_d = {shift_q[6:0], i_sda_in};
                    end else begin
                        shift_d = {shift_q[6:0], 1'b0};
                    end
                    if (bit_cnt_q == 3'd0) begin
                        sda_oe_d  = !rw_q;
                        sda_out_d = i_ack_in;
                        state_d   = ST_ACK_LOW;
                    end else begin
                        bit_cnt_d = bit_cnt_q - 3'd1;
                        if (rw_q) begin
                            sda_oe_d  = 1'b1;
                            sda_out_d = shift_q[6];
                        end
                        state_d = ST_BIT_LOW;
                    end
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_ACK_LOW: begin
                if (div_cnt_q == QUARTER_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    scl_d     = 1'b1;
                    state_d   = ST_ACK_HIGH;
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_ACK_HIGH: begin
                if (div_cnt_q == QUARTER_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    scl_d     = 1'b0;
                    if (rw_q) begin
                        ack_err_d = i_sda_in;
                    end else begin
                        rx_data_d = shift_q;
                    end
                    if (stop_q) begin
                        sda_oe_d  = 1'b1;
                        sda_out_d = 1'b0;
                        state_d   = ST_STOP;
                    end else begin
                        done_d  = 1'b1;
                        state_d = ST_IDLE;
                    end
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            ST_STOP: begin
                if (div_cnt_q == QUARTER_DIV_MAX) begin
                    div_cnt_d = 8'd0;
                    scl_d     = 1'b1;
                    sda_out_d = 1'b1;
                    sda_oe_d  = 1'b0;
                    done_d    = 1'b1;
                    state_d   = ST_IDLE;
                end else begin
                    div_cnt_d = div_cnt_q + 8'd1;
                end
            end

            default: begin
                state_d = ST_IDLE;
            end
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q   <= ST_IDLE;
            div_cnt_q <= 8'd0;
            bit_cnt_q <= 3'd0;
            shift_q   <= 8'd0;
            rw_q      <= 1'b0;
            stop_q    <= 1'b0;
            o_scl     <= 1'b1;
            o_sda_out <= 1'b1;
            o_sda_oe  <= 1'b0;
            o_ack_err <= 1'b0;
            o_done    <= 1'b0;
            o_rx_data <= 8'd0;
        end else begin
            state_q   <= state_d;
            div_cnt_q <= div_cnt_d;
            bit_cnt_q <= bit_cnt_d;
            shift_q   <= shift_d;
            rw_q      <= rw_d;
            stop_q    <= stop_d;
            o_scl     <= scl_d;
            o_sda_out <= sda_out_d;
            o_sda_oe  <= sda_oe_d;
            o_ack_err <= ack_err_d;
            o_done    <= done_d;
            o_rx_data <= rx_data_d;
        end
    end

endmodule
