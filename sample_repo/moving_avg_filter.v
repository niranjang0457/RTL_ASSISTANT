// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterized streaming power-of-2 moving-average FIR
//                filter for sensor smoothing with valid handshake.
// =========================================================================

module moving_avg_filter #(
    parameter DATA_WIDTH  = 16,
    parameter WINDOW_LOG2 = 2
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_valid,
    input  wire [DATA_WIDTH-1:0] i_sample,
    output reg                   o_valid,
    output reg  [DATA_WIDTH-1:0] o_avg
);

    localparam integer TAPS      = (1 << WINDOW_LOG2);
    localparam integer ACC_WIDTH = DATA_WIDTH + WINDOW_LOG2;

    reg [DATA_WIDTH-1:0] shift_q [0:TAPS-1];
    reg [ACC_WIDTH-1:0]  sum_q;
    integer              idx;

    wire [ACC_WIDTH-1:0] next_sum;
    assign next_sum = sum_q
                    + {{WINDOW_LOG2{1'b0}}, i_sample}
                    - {{WINDOW_LOG2{1'b0}}, shift_q[TAPS-1]};

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            sum_q   <= {ACC_WIDTH{1'b0}};
            o_valid <= 1'b0;
            o_avg   <= {DATA_WIDTH{1'b0}};
            for (idx = 0; idx < TAPS; idx = idx + 1) begin
                shift_q[idx] <= {DATA_WIDTH{1'b0}};
            end
        end else begin
            o_valid <= i_valid;
            if (i_valid) begin
                sum_q      <= next_sum;
                o_avg      <= next_sum[ACC_WIDTH-1:WINDOW_LOG2];
                shift_q[0] <= i_sample;
                for (idx = 1; idx < TAPS; idx = idx + 1) begin
                    shift_q[idx] <= shift_q[idx - 1];
                end
            end
        end
    end

endmodule
