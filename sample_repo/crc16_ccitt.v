// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable byte-wise CRC-16-CCITT (poly 0x1021,
//                init 0xFFFF) generator and checker.
// =========================================================================

module crc16_ccitt #(
    parameter [15:0] INIT_VAL = 16'hFFFF,
    parameter [15:0] POLY     = 16'h1021
) (
    input  wire        i_clk,
    input  wire        i_rst_n,
    input  wire        i_clear,
    input  wire        i_data_valid,
    input  wire [7:0]  i_data,
    output reg  [15:0] o_crc
);

    reg [15:0] crc_d;
    integer    bit_idx;
    reg [15:0] next_crc;

    always @(*) begin
        next_crc = o_crc;
        if (i_clear) begin
            crc_d = INIT_VAL;
        end else if (i_data_valid) begin
            next_crc = o_crc ^ {i_data, 8'h00};
            for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
                if (next_crc[15]) begin
                    next_crc = {next_crc[14:0], 1'b0} ^ POLY;
                end else begin
                    next_crc = {next_crc[14:0], 1'b0};
                end
            end
            crc_d = next_crc;
        end else begin
            crc_d = o_crc;
        end
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            o_crc <= INIT_VAL;
        end else begin
            o_crc <= crc_d;
        end
    end

endmodule
