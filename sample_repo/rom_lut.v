// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synchronous 16-entry 8-bit quarter-wave sine lookup table
//                (LUT) ROM with registered read output and valid flag.
// =========================================================================

module rom_lut #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 4
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_en,
    input  wire [ADDR_WIDTH-1:0] i_addr,
    output reg  [DATA_WIDTH-1:0] o_data,
    output reg                   o_valid
);

    reg [DATA_WIDTH-1:0] lut_val;

    always @(*) begin
        case (i_addr[3:0])
            4'h0: lut_val = 8'h00;
            4'h1: lut_val = 8'h19;
            4'h2: lut_val = 8'h31;
            4'h3: lut_val = 8'h4A;
            4'h4: lut_val = 8'h61;
            4'h5: lut_val = 8'h78;
            4'h6: lut_val = 8'h8D;
            4'h7: lut_val = 8'hA1;
            4'h8: lut_val = 8'hB4;
            4'h9: lut_val = 8'hC5;
            4'hA: lut_val = 8'hD4;
            4'hB: lut_val = 8'hE1;
            4'hC: lut_val = 8'hEC;
            4'hD: lut_val = 8'hF5;
            4'hE: lut_val = 8'hFB;
            4'hF: lut_val = 8'hFF;
            default: lut_val = 8'h00;
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_data  <= {DATA_WIDTH{1'b0}};
            o_valid <= 1'b0;
        end else begin
            o_valid <= i_en;
            if (i_en) begin
                o_data <= lut_val;
            end
        end
    end

endmodule
