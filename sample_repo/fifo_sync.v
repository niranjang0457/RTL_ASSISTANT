// =========================================================================
// Project      : RTL_ASSISTANT_SYNTHETIC_DEMO
// Author       : Demo
// Classification: SYNTHETIC PUBLIC DEMO DATA
// Description  : Parameterizable synchronous single-clock FIFO with full,
//                empty, and occupancy count outputs.
// =========================================================================

module fifo_sync #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 16
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_wr_en,
    input  wire [DATA_WIDTH-1:0] i_wr_data,
    input  wire                  i_rd_en,
    output reg  [DATA_WIDTH-1:0] o_rd_data,
    output wire                  o_full,
    output wire                  o_empty
);

    function integer clog2_v2k;
        input integer value;
        integer v;
        begin
            v = value - 1;
            for (clog2_v2k = 0; v > 0; clog2_v2k = clog2_v2k + 1) begin
                v = v >> 1;
            end
            if (clog2_v2k < 1) begin
                clog2_v2k = 1;
            end
        end
    endfunction

    localparam integer ADDR_WIDTH = clog2_v2k(DEPTH);
    localparam integer CNT_WIDTH  = clog2_v2k(DEPTH + 1);
    localparam [ADDR_WIDTH-1:0] LAST_ADDR = DEPTH[ADDR_WIDTH-1:0] - {{(ADDR_WIDTH-1){1'b0}}, 1'b1};

    reg [DATA_WIDTH-1:0] mem_q [0:DEPTH-1];
    reg [ADDR_WIDTH-1:0] wr_ptr_q;
    reg [ADDR_WIDTH-1:0] wr_ptr_d;
    reg [ADDR_WIDTH-1:0] rd_ptr_q;
    reg [ADDR_WIDTH-1:0] rd_ptr_d;
    reg [CNT_WIDTH-1:0]  count_q;
    reg [CNT_WIDTH-1:0]  count_d;

    wire do_write;
    wire do_read;

    assign o_full   = (count_q == DEPTH[CNT_WIDTH-1:0]);
    assign o_empty  = (count_q == {CNT_WIDTH{1'b0}});
    assign do_write = i_wr_en && !o_full;
    assign do_read  = i_rd_en && !o_empty;

    always @(*) begin
        wr_ptr_d = wr_ptr_q;
        rd_ptr_d = rd_ptr_q;
        count_d  = count_q;

        if (do_write) begin
            if (wr_ptr_q == LAST_ADDR) begin
                wr_ptr_d = {ADDR_WIDTH{1'b0}};
            end else begin
                wr_ptr_d = wr_ptr_q + {{(ADDR_WIDTH-1){1'b0}}, 1'b1};
            end
        end

        if (do_read) begin
            if (rd_ptr_q == LAST_ADDR) begin
                rd_ptr_d = {ADDR_WIDTH{1'b0}};
            end else begin
                rd_ptr_d = rd_ptr_q + {{(ADDR_WIDTH-1){1'b0}}, 1'b1};
            end
        end

        case ({do_write, do_read})
            2'b10:   count_d = count_q + {{(CNT_WIDTH-1){1'b0}}, 1'b1};
            2'b01:   count_d = count_q - {{(CNT_WIDTH-1){1'b0}}, 1'b1};
            default: count_d = count_q;
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            wr_ptr_q  <= {ADDR_WIDTH{1'b0}};
            rd_ptr_q  <= {ADDR_WIDTH{1'b0}};
            count_q   <= {CNT_WIDTH{1'b0}};
            o_rd_data <= {DATA_WIDTH{1'b0}};
        end else begin
            wr_ptr_q <= wr_ptr_d;
            rd_ptr_q <= rd_ptr_d;
            count_q  <= count_d;

            if (do_write) begin
                mem_q[wr_ptr_q] <= i_wr_data;
            end
            if (do_read) begin
                o_rd_data <= mem_q[rd_ptr_q];
            end
        end
    end

endmodule
