// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable 8N1 UART transmitter with external baud tick
//                enable and busy status output.
// =========================================================================

module uart_tx #(
    parameter DATA_WIDTH = 8
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_baud_tick,
    input  wire                  i_tx_start,
    input  wire [DATA_WIDTH-1:0] i_tx_data,
    output reg                   o_tx_serial,
    output wire                  o_tx_busy
);

    localparam [1:0] ST_IDLE  = 2'd0;
    localparam [1:0] ST_START = 2'd1;
    localparam [1:0] ST_DATA  = 2'd2;
    localparam [1:0] ST_STOP  = 2'd3;

    reg [1:0]            state_q;
    reg [1:0]            state_d;
    reg [DATA_WIDTH-1:0] shift_q;
    reg [DATA_WIDTH-1:0] shift_d;
    reg [3:0]            bit_idx_q;
    reg [3:0]            bit_idx_d;
    reg                  tx_serial_d;

    assign o_tx_busy = (state_q != ST_IDLE);

    always @(*) begin
        state_d     = state_q;
        shift_d     = shift_q;
        bit_idx_d   = bit_idx_q;
        tx_serial_d = o_tx_serial;

        case (state_q)
            ST_IDLE: begin
                tx_serial_d = 1'b1;
                bit_idx_d   = 4'd0;
                if (i_tx_start) begin
                    shift_d = i_tx_data;
                    state_d = ST_START;
                end
            end

            ST_START: begin
                tx_serial_d = 1'b0;
                if (i_baud_tick) begin
                    bit_idx_d = 4'd0;
                    state_d   = ST_DATA;
                end
            end

            ST_DATA: begin
                tx_serial_d = shift_q[0];
                if (i_baud_tick) begin
                    shift_d = {1'b0, shift_q[DATA_WIDTH-1:1]};
                    if (bit_idx_q == (DATA_WIDTH - 1)) begin
                        state_d = ST_STOP;
                    end else begin
                        bit_idx_d = bit_idx_q + 4'd1;
                    end
                end
            end

            ST_STOP: begin
                tx_serial_d = 1'b1;
                if (i_baud_tick) begin
                    state_d = ST_IDLE;
                end
            end

            default: begin
                state_d     = ST_IDLE;
                tx_serial_d = 1'b1;
            end
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q     <= ST_IDLE;
            shift_q     <= {DATA_WIDTH{1'b0}};
            bit_idx_q   <= 4'd0;
            o_tx_serial <= 1'b1;
        end else begin
            state_q     <= state_d;
            shift_q     <= shift_d;
            bit_idx_q   <= bit_idx_d;
            o_tx_serial <= tx_serial_d;
        end
    end

endmodule
