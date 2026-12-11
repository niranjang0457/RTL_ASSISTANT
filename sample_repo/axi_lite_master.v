// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Single-beat AXI4-Lite master controller supporting
//                command-driven 32-bit read and write transactions.
// =========================================================================

module axi_lite_master #(
    parameter ADDR_WIDTH = 4,
    parameter DATA_WIDTH = 32
) (
    input  wire                      i_clk,
    input  wire                      i_rst_n,
    // User command interface
    input  wire                      i_start,
    input  wire                      i_write_en,
    input  wire [ADDR_WIDTH-1:0]     i_addr,
    input  wire [DATA_WIDTH-1:0]     i_wdata,
    output reg  [DATA_WIDTH-1:0]     o_rdata,
    output reg                       o_done,
    output reg                       o_resp_err,
    output wire                      o_busy,
    // AXI4-Lite Write Address Channel
    output reg  [ADDR_WIDTH-1:0]     m_axi_awaddr,
    output reg                       m_axi_awvalid,
    input  wire                      m_axi_awready,
    // AXI4-Lite Write Data Channel
    output reg  [DATA_WIDTH-1:0]     m_axi_wdata,
    output reg  [(DATA_WIDTH/8)-1:0] m_axi_wstrb,
    output reg                       m_axi_wvalid,
    input  wire                      m_axi_wready,
    // AXI4-Lite Write Response Channel
    input  wire [1:0]                m_axi_bresp,
    input  wire                      m_axi_bvalid,
    output reg                       m_axi_bready,
    // AXI4-Lite Read Address Channel
    output reg  [ADDR_WIDTH-1:0]     m_axi_araddr,
    output reg                       m_axi_arvalid,
    input  wire                      m_axi_arready,
    // AXI4-Lite Read Data Channel
    input  wire [DATA_WIDTH-1:0]     m_axi_rdata,
    input  wire [1:0]                m_axi_rresp,
    input  wire                      m_axi_rvalid,
    output reg                       m_axi_rready
);

    localparam [1:0] ST_IDLE   = 2'd0;
    localparam [1:0] ST_WRITE  = 2'd1;
    localparam [1:0] ST_WRESP  = 2'd2;
    localparam [1:0] ST_READ   = 2'd3;

    reg [1:0] state_q;

    assign o_busy = (state_q != ST_IDLE);

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            state_q       <= ST_IDLE;
            o_rdata       <= {DATA_WIDTH{1'b0}};
            o_done        <= 1'b0;
            o_resp_err    <= 1'b0;
            m_axi_awaddr  <= {ADDR_WIDTH{1'b0}};
            m_axi_awvalid <= 1'b0;
            m_axi_wdata   <= {DATA_WIDTH{1'b0}};
            m_axi_wstrb   <= {(DATA_WIDTH/8){1'b1}};
            m_axi_wvalid  <= 1'b0;
            m_axi_bready  <= 1'b0;
            m_axi_araddr  <= {ADDR_WIDTH{1'b0}};
            m_axi_arvalid <= 1'b0;
            m_axi_rready  <= 1'b0;
        end else begin
            o_done <= 1'b0;

            case (state_q)
                ST_IDLE: begin
                    m_axi_awvalid <= 1'b0;
                    m_axi_wvalid  <= 1'b0;
                    m_axi_bready  <= 1'b0;
                    m_axi_arvalid <= 1'b0;
                    m_axi_rready  <= 1'b0;
                    if (i_start) begin
                        if (i_write_en) begin
                            m_axi_awaddr  <= i_addr;
                            m_axi_awvalid <= 1'b1;
                            m_axi_wdata   <= i_wdata;
                            m_axi_wstrb   <= {(DATA_WIDTH/8){1'b1}};
                            m_axi_wvalid  <= 1'b1;
                            state_q       <= ST_WRITE;
                        end else begin
                            m_axi_araddr  <= i_addr;
                            m_axi_arvalid <= 1'b1;
                            m_axi_rready  <= 1'b1;
                            state_q       <= ST_READ;
                        end
                    end
                end

                ST_WRITE: begin
                    if (m_axi_awvalid && m_axi_awready) begin
                        m_axi_awvalid <= 1'b0;
                    end
                    if (m_axi_wvalid && m_axi_wready) begin
                        m_axi_wvalid <= 1'b0;
                    end
                    if ((!m_axi_awvalid || m_axi_awready) && (!m_axi_wvalid || m_axi_wready)) begin
                        m_axi_bready <= 1'b1;
                        state_q      <= ST_WRESP;
                    end
                end

                ST_WRESP: begin
                    if (m_axi_bvalid && m_axi_bready) begin
                        o_resp_err   <= (m_axi_bresp != 2'b00);
                        m_axi_bready <= 1'b0;
                        o_done       <= 1'b1;
                        state_q      <= ST_IDLE;
                    end
                end

                ST_READ: begin
                    if (m_axi_arvalid && m_axi_arready) begin
                        m_axi_arvalid <= 1'b0;
                    end
                    if (m_axi_rvalid && m_axi_rready) begin
                        o_rdata      <= m_axi_rdata;
                        o_resp_err   <= (m_axi_rresp != 2'b00);
                        m_axi_rready <= 1'b0;
                        o_done       <= 1'b1;
                        state_q      <= ST_IDLE;
                    end
                end

                default: begin
                    state_q <= ST_IDLE;
                end
            endcase
        end
    end

endmodule
