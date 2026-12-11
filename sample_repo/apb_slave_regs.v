// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable AMBA APB slave register file with 4
//                32-bit control/status/data/config registers and zero wait states.
// =========================================================================

module apb_slave_regs #(
    parameter ADDR_WIDTH = 4,
    parameter DATA_WIDTH = 32
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_psel,
    input  wire                  i_penable,
    input  wire                  i_pwrite,
    input  wire [ADDR_WIDTH-1:0] i_paddr,
    input  wire [DATA_WIDTH-1:0] i_pwdata,
    output reg  [DATA_WIDTH-1:0] o_prdata,
    output wire                  o_pready,
    output wire                  o_pslverr,
    input  wire [DATA_WIDTH-1:0] i_status_in,
    output reg  [DATA_WIDTH-1:0] o_ctrl_reg,
    output reg  [DATA_WIDTH-1:0] o_tx_data_reg,
    output reg                   o_tx_wr_pulse,
    output reg  [DATA_WIDTH-1:0] o_cfg_reg
);

    localparam [ADDR_WIDTH-1:0] ADDR_CTRL   = 4'h0;
    localparam [ADDR_WIDTH-1:0] ADDR_STATUS = 4'h4;
    localparam [ADDR_WIDTH-1:0] ADDR_TXDATA = 4'h8;
    localparam [ADDR_WIDTH-1:0] ADDR_CFG    = 4'hC;

    assign o_pready  = 1'b1;
    assign o_pslverr = 1'b0;

    wire apb_write = i_psel && i_penable && i_pwrite;
    wire apb_read  = i_psel && !i_pwrite;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_prdata      <= {DATA_WIDTH{1'b0}};
            o_ctrl_reg    <= {DATA_WIDTH{1'b0}};
            o_tx_data_reg <= {DATA_WIDTH{1'b0}};
            o_tx_wr_pulse <= 1'b0;
            o_cfg_reg     <= {DATA_WIDTH{1'b0}};
        end else begin
            o_tx_wr_pulse <= 1'b0;

            if (apb_write) begin
                case (i_paddr)
                    ADDR_CTRL:   o_ctrl_reg <= i_pwdata;
                    ADDR_TXDATA: begin
                        o_tx_data_reg <= i_pwdata;
                        o_tx_wr_pulse <= 1'b1;
                    end
                    ADDR_CFG:    o_cfg_reg <= i_pwdata;
                    default: ;
                endcase
            end

            if (apb_read) begin
                case (i_paddr)
                    ADDR_CTRL:   o_prdata <= o_ctrl_reg;
                    ADDR_STATUS: o_prdata <= i_status_in;
                    ADDR_TXDATA: o_prdata <= o_tx_data_reg;
                    ADDR_CFG:    o_prdata <= o_cfg_reg;
                    default:     o_prdata <= {DATA_WIDTH{1'b0}};
                endcase
            end
        end
    end

endmodule
