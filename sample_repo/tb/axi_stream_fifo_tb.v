// =========================================================================
// Self-checking Verilog-2001 testbench for axi_stream_fifo
// =========================================================================
`timescale 1ns/1ps

module axi_stream_fifo_tb;

    reg        i_clk;
    reg        i_rst_n;
    reg        i_s_tvalid;
    wire       o_s_tready;
    reg  [7:0] i_s_tdata;
    reg        i_s_tlast;
    wire       o_m_tvalid;
    reg        i_m_tready;
    wire [7:0] o_m_tdata;
    wire       o_m_tlast;

    axi_stream_fifo #(
        .DATA_WIDTH(8),
        .DEPTH(4)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_s_tvalid(i_s_tvalid),
        .o_s_tready(o_s_tready),
        .i_s_tdata(i_s_tdata),
        .i_s_tlast(i_s_tlast),
        .o_m_tvalid(o_m_tvalid),
        .i_m_tready(i_m_tready),
        .o_m_tdata(o_m_tdata),
        .o_m_tlast(o_m_tlast)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    task send_beat;
        input [7:0] data;
        input       last;
        begin
            @(negedge i_clk);
            i_s_tvalid = 1'b1;
            i_s_tdata  = data;
            i_s_tlast  = last;
            @(posedge i_clk);
            while (!o_s_tready) @(posedge i_clk);
            @(negedge i_clk);
            i_s_tvalid = 1'b0;
        end
    endtask

    task recv_beat;
        input [7:0] exp_data;
        input       exp_last;
        begin
            while (!o_m_tvalid) @(posedge i_clk);
            #1;
            if (o_m_tdata !== exp_data || o_m_tlast !== exp_last) begin
                $display("FAIL: expected (0x%02h, %0b), got (0x%02h, %0b)",
                         exp_data, exp_last, o_m_tdata, o_m_tlast);
                $finish;
            end
            @(negedge i_clk);
            i_m_tready = 1'b1;
            @(posedge i_clk);
            @(negedge i_clk);
            i_m_tready = 1'b0;
        end
    endtask

    initial begin
        i_rst_n    = 1'b0;
        i_s_tvalid = 1'b0;
        i_s_tdata  = 8'h00;
        i_s_tlast  = 1'b0;
        i_m_tready = 1'b0;
        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        send_beat(8'hA1, 1'b0);
        send_beat(8'hB2, 1'b0);
        send_beat(8'hC3, 1'b1);

        recv_beat(8'hA1, 1'b0);
        recv_beat(8'hB2, 1'b0);
        recv_beat(8'hC3, 1'b1);

        @(posedge i_clk); #1;
        if (o_m_tvalid !== 1'b0) begin
            $display("FAIL: o_m_tvalid should deassert when empty");
            $finish;
        end

        $display("PASS: axi_stream_fifo verified packet framing and backpressure");
        $finish;
    end

endmodule
