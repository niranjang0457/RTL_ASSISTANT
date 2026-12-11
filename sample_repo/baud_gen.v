// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable integer clock divider generating single-cycle
//                baud enable ticks from CLK_FREQ_HZ and BAUD_RATE.
// =========================================================================

module baud_gen #(
    parameter CLK_FREQ_HZ = 50000000,
    parameter BAUD_RATE   = 115200
) (
    input  wire i_clk,
    input  wire i_rst_n,
    input  wire i_enable,
    output reg  o_baud_tick
);

    localparam integer DIVISOR = (CLK_FREQ_HZ / BAUD_RATE);
    localparam integer MAX_COUNT = (DIVISOR > 1) ? (DIVISOR - 1) : 0;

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

    localparam integer CNT_WIDTH = clog2_v2k(DIVISOR);

    reg [CNT_WIDTH-1:0] count_q;
    reg [CNT_WIDTH-1:0] count_d;
    reg                 tick_d;

    always @(*) begin
        count_d = count_q;
        tick_d  = 1'b0;

        if (!i_enable) begin
            count_d = {CNT_WIDTH{1'b0}};
            tick_d  = 1'b0;
        end else if (count_q == MAX_COUNT[CNT_WIDTH-1:0]) begin
            count_d = {CNT_WIDTH{1'b0}};
            tick_d  = 1'b1;
        end else begin
            count_d = count_q + {{(CNT_WIDTH-1){1'b0}}, 1'b1};
            tick_d  = 1'b0;
        end
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            count_q     <= {CNT_WIDTH{1'b0}};
            o_baud_tick <= 1'b0;
        end else begin
            count_q     <= count_d;
            o_baud_tick <= tick_d;
        end
    end

endmodule
