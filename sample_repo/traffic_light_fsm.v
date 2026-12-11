// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Deterministic 4-state Moore traffic light controller FSM
//                with pedestrian request latching and emergency override.
// =========================================================================

module traffic_light_fsm #(
    parameter GREEN_CYCLES  = 8,
    parameter YELLOW_CYCLES = 3
) (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire       i_ped_req,
    input  wire       i_emergency,
    output reg  [2:0] o_ns_light, // {R, Y, G}
    output reg  [2:0] o_ew_light, // {R, Y, G}
    output reg        o_ped_walk
);

    localparam [1:0] ST_NS_GREEN  = 2'd0;
    localparam [1:0] ST_NS_YELLOW = 2'd1;
    localparam [1:0] ST_EW_GREEN  = 2'd2;
    localparam [1:0] ST_EW_YELLOW = 2'd3;

    localparam [7:0] GREEN_MAX  = GREEN_CYCLES[7:0] - 8'd1;
    localparam [7:0] YELLOW_MAX = YELLOW_CYCLES[7:0] - 8'd1;

    reg [1:0] state_q;
    reg [1:0] state_d;
    reg [7:0] timer_q;
    reg [7:0] timer_d;
    reg       ped_latched_q;
    reg       ped_latched_d;

    always @(*) begin
        state_d       = state_q;
        timer_d       = timer_q;
        ped_latched_d = ped_latched_q | i_ped_req;
        o_ns_light    = 3'b100;
        o_ew_light    = 3'b100;
        o_ped_walk    = 1'b0;

        if (i_emergency) begin
            state_d    = ST_NS_GREEN;
            timer_d    = 8'd0;
            o_ns_light = 3'b001;
            o_ew_light = 3'b100;
        end else begin
            case (state_q)
                ST_NS_GREEN: begin
                    o_ns_light = 3'b001;
                    o_ew_light = 3'b100;
                    if (timer_q >= GREEN_MAX) begin
                        timer_d = 8'd0;
                        state_d = ST_NS_YELLOW;
                    end else begin
                        timer_d = timer_q + 8'd1;
                    end
                end

                ST_NS_YELLOW: begin
                    o_ns_light = 3'b010;
                    o_ew_light = 3'b100;
                    if (timer_q >= YELLOW_MAX) begin
                        timer_d = 8'd0;
                        state_d = ST_EW_GREEN;
                    end else begin
                        timer_d = timer_q + 8'd1;
                    end
                end

                ST_EW_GREEN: begin
                    o_ns_light = 3'b100;
                    o_ew_light = 3'b001;
                    o_ped_walk = ped_latched_q;
                    if (timer_q >= GREEN_MAX) begin
                        timer_d       = 8'd0;
                        ped_latched_d = 1'b0;
                        state_d       = ST_EW_YELLOW;
                    end else begin
                        timer_d = timer_q + 8'd1;
                    end
                end

                ST_EW_YELLOW: begin
                    o_ns_light = 3'b100;
                    o_ew_light = 3'b010;
                    if (timer_q >= YELLOW_MAX) begin
                        timer_d = 8'd0;
                        state_d = ST_NS_GREEN;
                    end else begin
                        timer_d = timer_q + 8'd1;
                    end
                end

                default: begin
                    state_d = ST_NS_GREEN;
                    timer_d = 8'd0;
                end
            endcase
        end
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q       <= ST_NS_GREEN;
            timer_q       <= 8'd0;
            ped_latched_q <= 1'b0;
        end else begin
            state_q       <= state_d;
            timer_q       <= timer_d;
            ped_latched_q <= ped_latched_d;
        end
    end

endmodule
