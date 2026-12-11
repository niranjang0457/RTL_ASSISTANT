// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Programmable one-shot pulse timer with configurable
//                retriggerable mode and active/done status outputs.
// =========================================================================

module oneshot_timer #(
    parameter WIDTH         = 16,
    parameter RETRIGGERABLE = 0
) (
    input  wire             i_clk,
    input  wire             i_rst_n,
    input  wire             i_trigger,
    input  wire [WIDTH-1:0] i_duration,
    output reg              o_pulse,
    output reg              o_done
);

    reg [WIDTH-1:0] cnt_q;
    reg             active_q;

    localparam [WIDTH-1:0] ZERO = {WIDTH{1'b0}};
    localparam [WIDTH-1:0] ONE  = {{(WIDTH-1){1'b0}}, 1'b1};

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            cnt_q    <= ZERO;
            active_q <= 1'b0;
            o_pulse  <= 1'b0;
            o_done   <= 1'b0;
        end else begin
            o_done <= 1'b0;
            if (i_trigger && (i_duration != ZERO) && (!active_q || (RETRIGGERABLE != 0))) begin
                cnt_q    <= i_duration;
                active_q <= 1'b1;
                o_pulse  <= 1'b1;
            end else if (active_q) begin
                if (cnt_q == ONE) begin
                    cnt_q    <= ZERO;
                    active_q <= 1'b0;
                    o_pulse  <= 1'b0;
                    o_done   <= 1'b1;
                end else begin
                    cnt_q   <= cnt_q - ONE;
                    o_pulse <= 1'b1;
                end
            end else begin
                o_pulse <= 1'b0;
            end
        end
    end

endmodule
