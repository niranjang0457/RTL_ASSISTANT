// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterized combinational barrel shifter supporting
//                logical left (00), logical right (01), and arithmetic
//                right (10) shifts.
// =========================================================================

module barrel_shifter #(
    parameter WIDTH      = 32,
    parameter SHAMT_BITS = 5
) (
    input  wire [WIDTH-1:0]      i_data,
    input  wire [SHAMT_BITS-1:0] i_shamt,
    input  wire [1:0]            i_mode, // 2'b00: SLL, 2'b01: SRL, 2'b10: SRA
    output reg  [WIDTH-1:0]      o_data
);

    localparam [1:0] MODE_SLL = 2'b00;
    localparam [1:0] MODE_SRL = 2'b01;
    localparam [1:0] MODE_SRA = 2'b10;

    always @(*) begin
        case (i_mode)
            MODE_SLL: o_data = i_data << i_shamt;
            MODE_SRL: o_data = i_data >> i_shamt;
            MODE_SRA: o_data = $signed(i_data) >>> i_shamt;
            default:  o_data = i_data;
        endcase
    end

endmodule
