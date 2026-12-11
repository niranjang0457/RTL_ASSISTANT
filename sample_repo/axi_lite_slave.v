// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable 32-bit AXI-Lite slave register interface
//                with independent AW/W handshakes and byte-lane WSTRB support.
// =========================================================================
// Supported 32-bit AXI-Lite Register Map (word-aligned offsets):
//   0x0 : CTRL_REG  (Read/Write)
//   0x4 : DATA_REG  (Read/Write)
// =========================================================================

module axi_lite_slave #(
    parameter ADDR_WIDTH = 4,
    parameter DATA_WIDTH = 32
) (
    input  wire                      i_clk,
    input  wire                      i_rst_n,

    // Write Address Channel
    input  wire [ADDR_WIDTH-1:0]     i_awaddr,
    input  wire                      i_awvalid,
    output reg                       o_awready,

    // Write Data Channel
    input  wire [DATA_WIDTH-1:0]     i_wdata,
    input  wire [(DATA_WIDTH/8)-1:0] i_wstrb,
    input  wire                      i_wvalid,
    output reg                       o_wready,

    // Write Response Channel
    output reg  [1:0]                o_bresp,
    output reg                       o_bvalid,
    input  wire                      i_bready,

    // Read Address Channel
    input  wire [ADDR_WIDTH-1:0]     i_araddr,
    input  wire                      i_arvalid,
    output reg                       o_arready,

    // Read Data Channel
    output reg  [DATA_WIDTH-1:0]     o_rdata,
    output reg  [1:0]                o_rresp,
    output reg                       o_rvalid,
    input  wire                      i_rready
);

    localparam [ADDR_WIDTH-1:0] ADDR_CTRL_REG = 4'h0;
    localparam [ADDR_WIDTH-1:0] ADDR_DATA_REG = 4'h4;
    localparam [1:0]            RESP_OKAY     = 2'b00;

    reg [DATA_WIDTH-1:0]   reg_ctrl_q;
    reg [DATA_WIDTH-1:0]   reg_data_q;
    reg [ADDR_WIDTH-1:0]   awaddr_latched_q;
    reg                    aw_seen_q;
    reg [DATA_WIDTH-1:0]   wdata_latched_q;
    reg [(DATA_WIDTH/8)-1:0] wstrb_latched_q;
    reg                    w_seen_q;

    integer byte_idx;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_awready        <= 1'b0;
            o_wready         <= 1'b0;
            o_bresp          <= RESP_OKAY;
            o_bvalid         <= 1'b0;
            o_arready        <= 1'b0;
            o_rdata          <= {DATA_WIDTH{1'b0}};
            o_rresp          <= RESP_OKAY;
            o_rvalid         <= 1'b0;
            reg_ctrl_q       <= {DATA_WIDTH{1'b0}};
            reg_data_q       <= {DATA_WIDTH{1'b0}};
            awaddr_latched_q <= {ADDR_WIDTH{1'b0}};
            aw_seen_q        <= 1'b0;
            wdata_latched_q  <= {DATA_WIDTH{1'b0}};
            wstrb_latched_q  <= {(DATA_WIDTH/8){1'b0}};
            w_seen_q         <= 1'b0;
        end else begin
            // Write Address handshake (independent of WVALID)
            if (i_awvalid && !aw_seen_q && !o_bvalid) begin
                o_awready        <= 1'b1;
                awaddr_latched_q <= i_awaddr;
                aw_seen_q        <= 1'b1;
            end else begin
                o_awready <= 1'b0;
            end

            // Write Data handshake (independent of AWVALID)
            if (i_wvalid && !w_seen_q && !o_bvalid) begin
                o_wready        <= 1'b1;
                wdata_latched_q <= i_wdata;
                wstrb_latched_q <= i_wstrb;
                w_seen_q        <= 1'b1;
            end else begin
                o_wready <= 1'b0;
            end

            // Commit write once both AW and W have been accepted
            if (aw_seen_q && w_seen_q && !o_bvalid) begin
                if (awaddr_latched_q == ADDR_CTRL_REG) begin
                    for (byte_idx = 0; byte_idx < (DATA_WIDTH / 8); byte_idx = byte_idx + 1) begin
                        if (wstrb_latched_q[byte_idx]) begin
                            reg_ctrl_q[(byte_idx*8) +: 8] <= wdata_latched_q[(byte_idx*8) +: 8];
                        end
                    end
                end else if (awaddr_latched_q == ADDR_DATA_REG) begin
                    for (byte_idx = 0; byte_idx < (DATA_WIDTH / 8); byte_idx = byte_idx + 1) begin
                        if (wstrb_latched_q[byte_idx]) begin
                            reg_data_q[(byte_idx*8) +: 8] <= wdata_latched_q[(byte_idx*8) +: 8];
                        end
                    end
                end
                o_bvalid  <= 1'b1;
                o_bresp   <= RESP_OKAY;
                aw_seen_q <= 1'b0;
                w_seen_q  <= 1'b0;
            end else if (o_bvalid && i_bready) begin
                o_bvalid <= 1'b0;
            end

            // Read Address and Read Data channels
            if (i_arvalid && !o_rvalid && !o_arready) begin
                o_arready <= 1'b1;
                o_rvalid  <= 1'b1;
                o_rresp   <= RESP_OKAY;
                case (i_araddr)
                    ADDR_CTRL_REG: o_rdata <= reg_ctrl_q;
                    ADDR_DATA_REG: o_rdata <= reg_data_q;
                    default:       o_rdata <= {DATA_WIDTH{1'b0}};
                endcase
            end else begin
                o_arready <= 1'b0;
                if (o_rvalid && i_rready) begin
                    o_rvalid <= 1'b0;
                end
            end
        end
    end

endmodule
