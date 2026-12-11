// =========================================================================
// Self-checking Verilog-2001 testbench for axis_pipeline_stage
// =========================================================================
`timescale 1ns/1ps

module axis_pipeline_stage_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_s_tvalid;
    wire        o_s_tready;
    reg  [31:0] i_s_tdata;
    reg  [3:0]  i_s_tkeep;
    reg         i_s_tlast;
    wire        o_m_tvalid;
    reg         i_m_tready;
    wire [31:0] o_m_tdata;
    wire [3:0]  o_m_tkeep;
    wire        o_m_tlast;

    axis_pipeline_stage #(.DATA_WIDTH(32)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_s_tvalid(i_s_tvalid),
        .o_s_tready(o_s_tready),
        .i_s_tdata(i_s_tdata),
        .i_s_tkeep(i_s_tkeep),
        .i_s_tlast(i_s_tlast),
        .o_m_tvalid(o_m_tvalid),
        .i_m_tready(i_m_tready),
        .o_m_tdata(o_m_tdata),
        .o_m_tkeep(o_m_tkeep),
        .o_m_tlast(o_m_tlast)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n    = 1'b0;
        i_s_tvalid = 1'b0;
        i_s_tdata  = 32'h0;
        i_s_tkeep  = 4'h0;
        i_s_tlast  = 1'b0;
        i_m_tready = 1'b0;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        // Push beat while downstream is stalled (m_tready=0)
        @(negedge i_clk);
        i_s_tvalid = 1'b1;
        i_s_tdata  = 32'h1122_3344;
        i_s_tkeep  = 4'hF;
        i_s_tlast  = 1'b1;
        @(posedge i_clk);
        #1;
        if (!o_m_tvalid || o_m_tdata !== 32'h1122_3344 || o_s_tready !== 1'b0) begin
            $display("FAIL: stall backpressure or data capture failed");
            $finish;
        end

        // Release downstream ready
        @(negedge i_clk);
        i_s_tvalid = 1'b0;
        i_m_tready = 1'b1;
        @(posedge i_clk);
        #1;
        if (o_m_tvalid !== 1'b0 || o_s_tready !== 1'b1) begin
            $display("FAIL: pipeline did not drain cleanly");
            $finish;
        end

        $display("PASS: axis_pipeline_stage backpressure and drain verified");
        $finish;
    end

endmodule
