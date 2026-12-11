// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable glitch-free PWM generator with buffered
//                period and duty-cycle registers updated on period wrap.
// =========================================================================

module pwm_gen #(
    parameter CNT_WIDTH = 16
) (
    input  wire                 i_clk,
    input  wire                 i_rst_n,
    input  wire                 i_en,
    input  wire [CNT_WIDTH-1:0] i_period,
    input  wire [CNT_WIDTH-1:0] i_duty,
    output reg                  o_pwm,
    output reg                  o_period_tick
);

    reg [CNT_WIDTH-1:0] cnt_q;
    reg [CNT_WIDTH-1:0] period_buf_q;
    reg [CNT_WIDTH-1:0] duty_buf_q;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            cnt_q         <= {CNT_WIDTH{1'b0}};
            period_buf_q  <= {CNT_WIDTH{1'b0}};
            duty_buf_q    <= {CNT_WIDTH{1'b0}};
            o_pwm         <= 1'b0;
            o_period_tick <= 1'b0;
        end else if (!i_en) begin
            cnt_q         <= {CNT_WIDTH{1'b0}};
            period_buf_q  <= i_period;
            duty_buf_q    <= i_duty;
            o_pwm         <= 1'b0;
            o_period_tick <= 1'b0;
        end else begin
            o_period_tick <= 1'b0;
            if (cnt_q >= period_buf_q) begin
                cnt_q         <= {CNT_WIDTH{1'b0}};
                period_buf_q  <= i_period;
                duty_buf_q    <= i_duty;
                o_period_tick <= 1'b1;
                o_pwm         <= (i_duty != {CNT_WIDTH{1'b0}});
            end else begin
                cnt_q <= cnt_q + {{(CNT_WIDTH-1){1'b0}}, 1'b1};
                o_pwm <= ((cnt_q + {{(CNT_WIDTH-1){1'b0}}, 1'b1}) < duty_buf_q);
            end
        end
    end

endmodule
