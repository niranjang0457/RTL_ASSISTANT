// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : AXI4-Stream forward-registered pipeline stage supporting
//                TDATA, TKEEP, and TLAST with zero-bubble backpressure.
// =========================================================================

module axis_pipeline_stage #(
    parameter DATA_WIDTH = 32
) (
    input  wire                      i_clk,
    input  wire                      i_rst_n,
    input  wire                      i_s_tvalid,
    output wire                      o_s_tready,
    input  wire [DATA_WIDTH-1:0]     i_s_tdata,
    input  wire [(DATA_WIDTH/8)-1:0] i_s_tkeep,
    input  wire                      i_s_tlast,
    output reg                       o_m_tvalid,
    input  wire                      i_m_tready,
    output reg  [DATA_WIDTH-1:0]     o_m_tdata,
    output reg  [(DATA_WIDTH/8)-1:0] o_m_tkeep,
    output reg                       o_m_tlast
);

    assign o_s_tready = !o_m_tvalid || i_m_tready;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_m_tvalid <= 1'b0;
            o_m_tdata  <= {DATA_WIDTH{1'b0}};
            o_m_tkeep  <= {(DATA_WIDTH/8){1'b0}};
            o_m_tlast  <= 1'b0;
        end else if (o_s_tready) begin
            o_m_tvalid <= i_s_tvalid;
            if (i_s_tvalid) begin
                o_m_tdata <= i_s_tdata;
                o_m_tkeep <= i_s_tkeep;
                o_m_tlast <= i_s_tlast;
            end
        end
    end

endmodule
