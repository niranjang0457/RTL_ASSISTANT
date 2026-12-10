// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Glitch-free input synchronizer and counter-based debouncer
//                with level, rising-edge, and falling-edge pulse outputs.
// =========================================================================

module debouncer #(
    parameter STABLE_CYCLES = 16
) (
    input  wire i_clk,
    input  wire i_rst_n,
    input  wire i_noisy,
    output reg  o_clean,
    output reg  o_rise_pulse,
    output reg  o_fall_pulse
);

    function integer clog2_v2k;
        input integer value;
        integer v;
        begin
            v = value - 1;
            for (clog2_v2k = 0; v > 0; clog2_v2k = clog2_v2k + 1) begin
                v = v >> 1;
            end
            if (clog2_v2k < 1) begin
                clog2_v2k = 1;
            end
        end
    endfunction

    localparam integer CNT_WIDTH = clog2_v2k(STABLE_CYCLES + 1);
    localparam integer MAX_COUNT = (STABLE_CYCLES > 0) ? (STABLE_CYCLES - 1) : 0;

    reg                 sync1_q;
    reg                 sync2_q;
    reg [CNT_WIDTH-1:0] cnt_q;
    reg [CNT_WIDTH-1:0] cnt_d;
    reg                 clean_d;
    reg                 rise_d;
    reg                 fall_d;

    always @(*) begin
        cnt_d   = cnt_q;
        clean_d = o_clean;
        rise_d  = 1'b0;
        fall_d  = 1'b0;

        if (sync2_q == o_clean) begin
            cnt_d = {CNT_WIDTH{1'b0}};
        end else if (cnt_q == MAX_COUNT[CNT_WIDTH-1:0]) begin
            cnt_d   = {CNT_WIDTH{1'b0}};
            clean_d = sync2_q;
            rise_d  = sync2_q;
            fall_d  = ~sync2_q;
        end else begin
            cnt_d = cnt_q + {{(CNT_WIDTH-1){1'b0}}, 1'b1};
        end
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            sync1_q      <= 1'b0;
            sync2_q      <= 1'b0;
            cnt_q        <= {CNT_WIDTH{1'b0}};
            o_clean      <= 1'b0;
            o_rise_pulse <= 1'b0;
            o_fall_pulse <= 1'b0;
        end else begin
            sync1_q      <= i_noisy;
            sync2_q      <= sync1_q;
            cnt_q        <= cnt_d;
            o_clean      <= clean_d;
            o_rise_pulse <= rise_d;
            o_fall_pulse <= fall_d;
        end
    end

endmodule
