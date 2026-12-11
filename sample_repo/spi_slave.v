// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Synthesizable SPI Mode-0 (CPOL=0, CPHA=0) slave interface
//                with synchronized SCLK/CS_N and byte-level valid/data handshake.
// =========================================================================

module spi_slave #(
    parameter DATA_WIDTH = 8
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_sclk,
    input  wire                  i_cs_n,
    input  wire                  i_mosi,
    output reg                   o_miso,
    input  wire [DATA_WIDTH-1:0] i_tx_data,
    output reg  [DATA_WIDTH-1:0] o_rx_data,
    output reg                   o_rx_valid
);

    reg [1:0] sclk_sync_q;
    reg [1:0] cs_sync_q;
    reg [1:0] mosi_sync_q;

    reg [DATA_WIDTH-2:0] rx_shift_q;
    reg [DATA_WIDTH-1:0] tx_shift_q;
    reg [3:0]            bit_cnt_q;
    localparam [3:0]     DATA_BITS_MAX = DATA_WIDTH[3:0] - 4'd1;

    wire sclk_rise = (sclk_sync_q == 2'b01);
    wire sclk_fall = (sclk_sync_q == 2'b10);
    wire cs_active = ~cs_sync_q[1];
    wire cs_fall   = (cs_sync_q == 2'b10);

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            sclk_sync_q <= 2'b00;
            cs_sync_q   <= 2'b11;
            mosi_sync_q <= 2'b00;
            rx_shift_q  <= {(DATA_WIDTH-1){1'b0}};
            tx_shift_q  <= {DATA_WIDTH{1'b0}};
            bit_cnt_q   <= 4'd0;
            o_miso      <= 1'b0;
            o_rx_data   <= {DATA_WIDTH{1'b0}};
            o_rx_valid  <= 1'b0;
        end else begin
            sclk_sync_q <= {sclk_sync_q[0], i_sclk};
            cs_sync_q   <= {cs_sync_q[0], i_cs_n};
            mosi_sync_q <= {mosi_sync_q[0], i_mosi};
            o_rx_valid  <= 1'b0;

            if (cs_fall) begin
                tx_shift_q <= i_tx_data;
                o_miso     <= i_tx_data[DATA_WIDTH-1];
                bit_cnt_q  <= 4'd0;
            end else if (!cs_active) begin
                bit_cnt_q <= 4'd0;
                o_miso    <= 1'b0;
            end else begin
                if (sclk_rise) begin
                    rx_shift_q <= {rx_shift_q[DATA_WIDTH-3:0], mosi_sync_q[1]};
                    if (bit_cnt_q == DATA_BITS_MAX) begin
                        o_rx_data  <= {rx_shift_q[DATA_WIDTH-2:0], mosi_sync_q[1]};
                        o_rx_valid <= 1'b1;
                        bit_cnt_q  <= 4'd0;
                    end else begin
                        bit_cnt_q <= bit_cnt_q + 4'd1;
                    end
                end
                if (sclk_fall) begin
                    tx_shift_q <= {tx_shift_q[DATA_WIDTH-2:0], 1'b0};
                    o_miso     <= tx_shift_q[DATA_WIDTH-2];
                end
            end
        end
    end

endmodule
