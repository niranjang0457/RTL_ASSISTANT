// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterized Valid/Ready Pipeline Skid Buffer that breaks
//                combinational ready paths with zero bubble cycles.
// =========================================================================

module skid_buffer #(
    parameter DATA_WIDTH = 32
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,

    // Upstream interface
    input  wire                  i_valid,
    output wire                  o_ready,
    input  wire [DATA_WIDTH-1:0] i_data,

    // Downstream interface
    output reg                   o_valid,
    input  wire                  i_ready,
    output reg  [DATA_WIDTH-1:0] o_data
);

    localparam [1:0] ST_EMPTY = 2'd0;
    localparam [1:0] ST_BUSY  = 2'd1;
    localparam [1:0] ST_FULL  = 2'd2;

    reg [1:0]            state_q;
    reg [1:0]            state_d;
    reg [DATA_WIDTH-1:0] skid_data_q;
    reg [DATA_WIDTH-1:0] skid_data_d;
    reg [DATA_WIDTH-1:0] out_data_d;
    reg                  out_valid_d;

    assign o_ready = (state_q != ST_FULL);

    always @(*) begin
        state_d     = state_q;
        skid_data_d = skid_data_q;
        out_data_d  = o_data;
        out_valid_d = o_valid;

        case (state_q)
            ST_EMPTY: begin
                out_valid_d = 1'b0;
                if (i_valid) begin
                    out_data_d  = i_data;
                    out_valid_d = 1'b1;
                    state_d     = ST_BUSY;
                end
            end

            ST_BUSY: begin
                if (i_valid && i_ready) begin
                    // Downstream accepts current, upstream provides next
                    out_data_d  = i_data;
                    out_valid_d = 1'b1;
                    state_d     = ST_BUSY;
                end else if (!i_valid && i_ready) begin
                    // Downstream drains, nothing new from upstream
                    out_valid_d = 1'b0;
                    state_d     = ST_EMPTY;
                end else if (i_valid && !i_ready) begin
                    // Downstream stalled, capture upstream into skid register
                    skid_data_d = i_data;
                    state_d     = ST_FULL;
                end
            end

            ST_FULL: begin
                if (i_ready) begin
                    // Downstream accepts output; move skid into output
                    out_data_d  = skid_data_q;
                    out_valid_d = 1'b1;
                    state_d     = ST_BUSY;
                end
            end

            default: begin
                state_d     = ST_EMPTY;
                out_valid_d = 1'b0;
            end
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q     <= ST_EMPTY;
            skid_data_q <= {DATA_WIDTH{1'b0}};
            o_data      <= {DATA_WIDTH{1'b0}};
            o_valid     <= 1'b0;
        end else begin
            state_q     <= state_d;
            skid_data_q <= skid_data_d;
            o_data      <= out_data_d;
            o_valid     <= out_valid_d;
        end
    end

endmodule
