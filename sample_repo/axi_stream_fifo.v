// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synchronous AXI4-Stream FIFO wrapping fifo_sync with
//                tvalid/tready/tdata/tlast packet framing and prefetch.
// =========================================================================

module axi_stream_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 16
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    // Slave AXI4-Stream input
    input  wire                  i_s_tvalid,
    output wire                  o_s_tready,
    input  wire [DATA_WIDTH-1:0] i_s_tdata,
    input  wire                  i_s_tlast,
    // Master AXI4-Stream output
    output reg                   o_m_tvalid,
    input  wire                  i_m_tready,
    output wire [DATA_WIDTH-1:0] o_m_tdata,
    output wire                  o_m_tlast
);

    wire [DATA_WIDTH:0] fifo_rd_data;
    wire                fifo_full;
    wire                fifo_empty;
    wire                fifo_wr_en;
    wire                fifo_rd_en;

    assign o_s_tready = ~fifo_full;
    assign fifo_wr_en = i_s_tvalid && o_s_tready;
    assign fifo_rd_en = (~fifo_empty) && (~o_m_tvalid || i_m_tready);

    assign o_m_tlast = fifo_rd_data[DATA_WIDTH];
    assign o_m_tdata = fifo_rd_data[DATA_WIDTH-1:0];

    fifo_sync #(
        .DATA_WIDTH(DATA_WIDTH + 1),
        .DEPTH(DEPTH)
    ) u_fifo (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_wr_en(fifo_wr_en),
        .i_wr_data({i_s_tlast, i_s_tdata}),
        .i_rd_en(fifo_rd_en),
        .o_rd_data(fifo_rd_data),
        .o_full(fifo_full),
        .o_empty(fifo_empty)
    );

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_m_tvalid <= 1'b0;
        end else if (fifo_rd_en) begin
            o_m_tvalid <= 1'b1;
        end else if (i_m_tready) begin
            o_m_tvalid <= 1'b0;
        end
    end

endmodule
