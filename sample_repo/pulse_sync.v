// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Toggle-based single-cycle pulse synchronizer across
//                independent clock domains reusing sync_2ff and edge_detector.
// =========================================================================

module pulse_sync (
    input  wire i_src_clk,
    input  wire i_src_rst_n,
    input  wire i_src_pulse,
    input  wire i_dst_clk,
    input  wire i_dst_rst_n,
    output wire o_dst_pulse
);

    reg  src_toggle_q;
    wire dst_toggle_sync;

    always @(posedge i_src_clk or negedge i_src_rst_n) begin
        if (!i_src_rst_n) begin
            src_toggle_q <= 1'b0;
        end else if (i_src_pulse) begin
            src_toggle_q <= ~src_toggle_q;
        end
    end

    sync_2ff #(
        .WIDTH(1),
        .STAGES(2)
    ) u_sync (
        .i_clk(i_dst_clk),
        .i_rst_n(i_dst_rst_n),
        .i_async_data(src_toggle_q),
        .o_sync_data(dst_toggle_sync)
    );

    edge_detector #(
        .WIDTH(1),
        .RESET_VAL(0)
    ) u_edge (
        .i_clk(i_dst_clk),
        .i_rst_n(i_dst_rst_n),
        .i_sig(dst_toggle_sync),
        /* verilator lint_off PINCONNECTEMPTY */
        .o_rise_pulse(),
        .o_fall_pulse(),
        /* verilator lint_on PINCONNECTEMPTY */
        .o_any_pulse(o_dst_pulse)
    );

endmodule
