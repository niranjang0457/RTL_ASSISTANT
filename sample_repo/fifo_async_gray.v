// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Dual-clock asynchronous FIFO using Gray-code pointers and
//                multi-stage sync_2ff synchronizers for safe CDC transfers.
// =========================================================================

module fifo_async_gray #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 4
) (
    input  wire                  i_wr_clk,
    input  wire                  i_wr_rst_n,
    input  wire                  i_wr_en,
    input  wire [DATA_WIDTH-1:0] i_wr_data,
    output wire                  o_wr_full,

    input  wire                  i_rd_clk,
    input  wire                  i_rd_rst_n,
    input  wire                  i_rd_en,
    output reg  [DATA_WIDTH-1:0] o_rd_data,
    output wire                  o_rd_empty
);

    localparam integer DEPTH     = (1 << ADDR_WIDTH);
    localparam integer PTR_WIDTH = ADDR_WIDTH + 1;

    reg [DATA_WIDTH-1:0] mem_q [0:DEPTH-1];

    reg  [PTR_WIDTH-1:0] wr_bin_q;
    reg  [PTR_WIDTH-1:0] wr_gray_q;
    reg  [PTR_WIDTH-1:0] rd_bin_q;
    reg  [PTR_WIDTH-1:0] rd_gray_q;

    wire [PTR_WIDTH-1:0] rd_gray_sync;
    wire [PTR_WIDTH-1:0] wr_gray_sync;

    wire wr_accept = i_wr_en && !o_wr_full;
    wire rd_accept = i_rd_en && !o_rd_empty;

    wire [PTR_WIDTH-1:0] wr_bin_next  = wr_bin_q + {{(PTR_WIDTH-1){1'b0}}, wr_accept};
    wire [PTR_WIDTH-1:0] wr_gray_next = (wr_bin_next >> 1) ^ wr_bin_next;

    wire [PTR_WIDTH-1:0] rd_bin_next  = rd_bin_q + {{(PTR_WIDTH-1){1'b0}}, rd_accept};
    wire [PTR_WIDTH-1:0] rd_gray_next = (rd_bin_next >> 1) ^ rd_bin_next;

    sync_2ff #(
        .WIDTH(PTR_WIDTH),
        .STAGES(2)
    ) u_sync_r2w (
        .i_clk(i_wr_clk),
        .i_rst_n(i_wr_rst_n),
        .i_async_data(rd_gray_q),
        .o_sync_data(rd_gray_sync)
    );

    sync_2ff #(
        .WIDTH(PTR_WIDTH),
        .STAGES(2)
    ) u_sync_w2r (
        .i_clk(i_rd_clk),
        .i_rst_n(i_rd_rst_n),
        .i_async_data(wr_gray_q),
        .o_sync_data(wr_gray_sync)
    );

    assign o_wr_full  = (wr_gray_q == {~rd_gray_sync[PTR_WIDTH-1:PTR_WIDTH-2], rd_gray_sync[PTR_WIDTH-3:0]});
    assign o_rd_empty = (rd_gray_q == wr_gray_sync);

    always @(posedge i_wr_clk or negedge i_wr_rst_n) begin
        if (!i_wr_rst_n) begin
            wr_bin_q  <= {PTR_WIDTH{1'b0}};
            wr_gray_q <= {PTR_WIDTH{1'b0}};
        end else begin
            wr_bin_q  <= wr_bin_next;
            wr_gray_q <= wr_gray_next;
            if (wr_accept) begin
                mem_q[wr_bin_q[ADDR_WIDTH-1:0]] <= i_wr_data;
            end
        end
    end

    always @(posedge i_rd_clk or negedge i_rd_rst_n) begin
        if (!i_rd_rst_n) begin
            rd_bin_q  <= {PTR_WIDTH{1'b0}};
            rd_gray_q <= {PTR_WIDTH{1'b0}};
            o_rd_data <= {DATA_WIDTH{1'b0}};
        end else begin
            rd_bin_q  <= rd_bin_next;
            rd_gray_q <= rd_gray_next;
            if (rd_accept) begin
                o_rd_data <= mem_q[rd_bin_q[ADDR_WIDTH-1:0]];
            end
        end
    end

endmodule
