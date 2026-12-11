// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : 32-bit programmable timer/counter with 16-bit prescaler,
//                auto-reload mode, and sticky interrupt flag.
// =========================================================================

module timer_32bit (
    input  wire        i_clk,
    input  wire        i_rst_n,
    input  wire        i_en,
    input  wire        i_auto_reload,
    input  wire        i_clr_irq,
    input  wire [15:0] i_prescale,
    input  wire [31:0] i_reload_val,
    output reg  [31:0] o_count,
    output reg         o_irq
);

    reg [15:0] prescale_cnt_q;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            prescale_cnt_q <= 16'd0;
            o_count        <= 32'd0;
            o_irq          <= 1'b0;
        end else begin
            if (i_clr_irq) begin
                o_irq <= 1'b0;
            end

            if (!i_en) begin
                prescale_cnt_q <= 16'd0;
                o_count        <= 32'd0;
            end else begin
                if (prescale_cnt_q >= i_prescale) begin
                    prescale_cnt_q <= 16'd0;
                    if (o_count >= i_reload_val) begin
                        o_irq <= 1'b1;
                        if (i_auto_reload) begin
                            o_count <= 32'd0;
                        end
                    end else begin
                        o_count <= o_count + 32'd1;
                    end
                end else begin
                    prescale_cnt_q <= prescale_cnt_q + 16'd1;
                end
            end
        end
    end

endmodule
