// =========================================================================
// Self-checking Verilog-2001 testbench for skid_buffer
// =========================================================================
`timescale 1ns/1ps

module skid_buffer_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_valid;
    wire        o_ready;
    reg  [15:0] i_data;
    wire        o_valid;
    reg         i_ready;
    wire [15:0] o_data;

    skid_buffer #(.DATA_WIDTH(16)) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_valid(i_valid),
        .o_ready(o_ready),
        .i_data(i_data),
        .o_valid(o_valid),
        .i_ready(i_ready),
        .o_data(o_data)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    initial begin
        i_rst_n = 1'b0;
        i_valid = 1'b0;
        i_data  = 16'h0000;
        i_ready = 1'b0;

        @(posedge i_clk);
        @(posedge i_clk);
        i_rst_n = 1'b1;

        // Push 1st item while downstream stalled
        @(negedge i_clk);
        i_valid = 1'b1;
        i_data  = 16'h1111;
        @(posedge i_clk);
        #1;
        if (!o_valid || o_data !== 16'h1111 || !o_ready) begin
            $display("FAIL: 1st item should be at output and ready high");
            $finish;
        end

        // Push 2nd item while downstream still stalled -> enters skid
        @(negedge i_clk);
        i_data = 16'h2222;
        @(posedge i_clk);
        #1;
        if (o_ready !== 1'b0 || o_data !== 16'h1111) begin
            $display("FAIL: buffer should be full with o_ready=0");
            $finish;
        end

        // Drain 1st item
        @(negedge i_clk);
        i_valid = 1'b0;
        i_ready = 1'b1;
        @(posedge i_clk);
        #1;
        if (!o_valid || o_data !== 16'h2222 || !o_ready) begin
            $display("FAIL: 2nd item from skid not presented");
            $finish;
        end

        // Drain 2nd item
        @(posedge i_clk);
        #1;
        if (o_valid !== 1'b0) begin
            $display("FAIL: buffer should be empty");
            $finish;
        end

        $display("PASS: skid_buffer_tb");
        $finish;
    end

endmodule
