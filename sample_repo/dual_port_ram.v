// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable simple dual-port synchronous RAM with
//                independent write port (A) and read port (B).
// =========================================================================

module dual_port_ram #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 4
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_we_a,
    input  wire [ADDR_WIDTH-1:0] i_addr_a,
    input  wire [DATA_WIDTH-1:0] i_wdata_a,
    input  wire                  i_re_b,
    input  wire [ADDR_WIDTH-1:0] i_addr_b,
    output reg  [DATA_WIDTH-1:0] o_rdata_b
);

    localparam integer DEPTH = (1 << ADDR_WIDTH);
    reg [DATA_WIDTH-1:0] mem_q [0:DEPTH-1];

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_rdata_b <= {DATA_WIDTH{1'b0}};
        end else begin
            if (i_we_a) begin
                mem_q[i_addr_a] <= i_wdata_a;
            end
            if (i_re_b) begin
                if (i_we_a && (i_addr_a == i_addr_b)) begin
                    o_rdata_b <= i_wdata_a;
                end else begin
                    o_rdata_b <= mem_q[i_addr_b];
                end
            end
        end
    end

endmodule
