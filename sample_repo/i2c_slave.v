// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable 7-bit-addressed I2C slave receiver/transmitter
//                with START/STOP detection and ACK generation.
// =========================================================================

module i2c_slave #(
    parameter SLAVE_ADDR = 7'h42
) (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_scl,
    input  wire       i_sda_in,
    output reg        o_sda_out,
    output reg        o_sda_oe,
    input  wire [7:0] i_tx_data,
    output reg  [7:0] o_rx_data,
    output reg        o_rx_valid
);

    localparam [2:0] ST_IDLE     = 3'd0;
    localparam [2:0] ST_ADDR     = 3'd1;
    localparam [2:0] ST_ADDR_ACK = 3'd2;
    localparam [2:0] ST_RX_DATA  = 3'd3;
    localparam [2:0] ST_RX_ACK   = 3'd4;
    localparam [2:0] ST_TX_DATA  = 3'd5;

    reg [2:0] scl_sync_q;
    reg [2:0] sda_sync_q;
    reg [2:0] state_q;
    reg [3:0] bit_cnt_q;
    reg [7:0] shift_q;
    reg       rw_q;

    wire scl_high  = scl_sync_q[1];
    wire scl_rise  = (scl_sync_q[2:1] == 2'b01);
    wire scl_fall  = (scl_sync_q[2:1] == 2'b10);
    wire sda_rise  = (sda_sync_q[2:1] == 2'b01);
    wire sda_fall  = (sda_sync_q[2:1] == 2'b10);
    wire start_det = scl_high && sda_fall;
    wire stop_det  = scl_high && sda_rise;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            scl_sync_q <= 3'b111;
            sda_sync_q <= 3'b111;
            state_q    <= ST_IDLE;
            bit_cnt_q  <= 4'd0;
            shift_q    <= 8'd0;
            rw_q       <= 1'b0;
            o_sda_out  <= 1'b1;
            o_sda_oe   <= 1'b0;
            o_rx_data  <= 8'd0;
            o_rx_valid <= 1'b0;
        end else begin
            scl_sync_q <= {scl_sync_q[1:0], i_scl};
            sda_sync_q <= {sda_sync_q[1:0], i_sda_in};
            o_rx_valid <= 1'b0;

            if (start_det) begin
                state_q   <= ST_ADDR;
                bit_cnt_q <= 4'd0;
                o_sda_oe  <= 1'b0;
            end else if (stop_det) begin
                state_q  <= ST_IDLE;
                o_sda_oe <= 1'b0;
            end else begin
                case (state_q)
                    ST_IDLE: begin
                        o_sda_oe <= 1'b0;
                    end

                    ST_ADDR: begin
                        if (scl_rise) begin
                            shift_q <= {shift_q[6:0], sda_sync_q[1]};
                            if (bit_cnt_q == 4'd7) begin
                                bit_cnt_q <= 4'd0;
                                rw_q      <= sda_sync_q[1];
                                if (shift_q[6:0] == SLAVE_ADDR) begin
                                    state_q <= ST_ADDR_ACK;
                                end else begin
                                    state_q <= ST_IDLE;
                                end
                            end else begin
                                bit_cnt_q <= bit_cnt_q + 4'd1;
                            end
                        end
                    end

                    ST_ADDR_ACK: begin
                        if (scl_fall) begin
                            if (o_sda_oe) begin
                                if (rw_q) begin
                                    shift_q   <= i_tx_data;
                                    o_sda_out <= i_tx_data[7];
                                    o_sda_oe  <= 1'b1;
                                    state_q   <= ST_TX_DATA;
                                end else begin
                                    o_sda_oe <= 1'b0;
                                    state_q  <= ST_RX_DATA;
                                end
                            end else begin
                                o_sda_out <= 1'b0;
                                o_sda_oe  <= 1'b1;
                            end
                        end
                    end

                    ST_RX_DATA: begin
                        if (scl_rise) begin
                            shift_q <= {shift_q[6:0], sda_sync_q[1]};
                            if (bit_cnt_q == 4'd7) begin
                                bit_cnt_q  <= 4'd0;
                                o_rx_data  <= {shift_q[6:0], sda_sync_q[1]};
                                o_rx_valid <= 1'b1;
                                state_q    <= ST_RX_ACK;
                            end else begin
                                bit_cnt_q <= bit_cnt_q + 4'd1;
                            end
                        end
                    end

                    ST_RX_ACK: begin
                        if (scl_fall) begin
                            if (o_sda_oe) begin
                                o_sda_oe <= 1'b0;
                                state_q  <= ST_RX_DATA;
                            end else begin
                                o_sda_out <= 1'b0;
                                o_sda_oe  <= 1'b1;
                            end
                        end
                    end

                    ST_TX_DATA: begin
                        if (scl_fall) begin
                            if (bit_cnt_q == 4'd7) begin
                                o_sda_oe <= 1'b0;
                                state_q  <= ST_IDLE;
                            end else begin
                                bit_cnt_q <= bit_cnt_q + 4'd1;
                                shift_q   <= {shift_q[6:0], 1'b0};
                                o_sda_out <= shift_q[6];
                            end
                        end
                    end

                    default: begin
                        state_q  <= ST_IDLE;
                        o_sda_oe <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule
