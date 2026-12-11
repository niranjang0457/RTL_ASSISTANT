// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Programmable watchdog timer with kick/refresh input and
//                configurable timeout reset pulse generation.
// =========================================================================

module watchdog_timer #(
    parameter CNT_WIDTH   = 32,
    parameter PULSE_CYCLES = 4
) (
    input  wire                 i_clk,
    input  wire                 i_rst_n,
    input  wire                 i_en,
    input  wire                 i_kick,
    input  wire [CNT_WIDTH-1:0] i_timeout_val,
    output reg                  o_wdt_reset_pulse,
    output reg                  o_expired
);

    localparam [1:0] ST_IDLE    = 2'd0;
    localparam [1:0] ST_COUNT   = 2'd1;
    localparam [1:0] ST_EXPIRED = 2'd2;

    reg [1:0]           state_q;
    reg [CNT_WIDTH-1:0] cnt_q;
    reg [7:0]           pulse_cnt_q;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q           <= ST_IDLE;
            cnt_q             <= {CNT_WIDTH{1'b0}};
            pulse_cnt_q       <= 8'd0;
            o_wdt_reset_pulse <= 1'b0;
            o_expired         <= 1'b0;
        end else begin
            case (state_q)
                ST_IDLE: begin
                    cnt_q             <= {CNT_WIDTH{1'b0}};
                    pulse_cnt_q       <= 8'd0;
                    o_wdt_reset_pulse <= 1'b0;
                    o_expired         <= 1'b0;
                    if (i_en) begin
                        state_q <= ST_COUNT;
                    end
                end

                ST_COUNT: begin
                    o_wdt_reset_pulse <= 1'b0;
                    if (!i_en) begin
                        state_q <= ST_IDLE;
                    end else if (i_kick) begin
                        cnt_q <= {CNT_WIDTH{1'b0}};
                    end else if (cnt_q >= i_timeout_val) begin
                        state_q           <= ST_EXPIRED;
                        o_expired         <= 1'b1;
                        o_wdt_reset_pulse <= 1'b1;
                        pulse_cnt_q       <= 8'd1;
                    end else begin
                        cnt_q <= cnt_q + {{(CNT_WIDTH-1){1'b0}}, 1'b1};
                    end
                end

                ST_EXPIRED: begin
                    if (pulse_cnt_q >= PULSE_CYCLES[7:0]) begin
                        o_wdt_reset_pulse <= 1'b0;
                    end else begin
                        pulse_cnt_q <= pulse_cnt_q + 8'd1;
                    end
                    if (!i_en) begin
                        o_expired         <= 1'b0;
                        o_wdt_reset_pulse <= 1'b0;
                        state_q           <= ST_IDLE;
                    end else if (i_kick) begin
                        o_expired         <= 1'b0;
                        o_wdt_reset_pulse <= 1'b0;
                        cnt_q             <= {CNT_WIDTH{1'b0}};
                        state_q           <= ST_COUNT;
                    end
                end

                default: begin
                    state_q <= ST_IDLE;
                end
            endcase
        end
    end

endmodule
