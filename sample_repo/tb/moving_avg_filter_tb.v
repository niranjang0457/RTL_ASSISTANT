// =========================================================================
// Self-checking Verilog-2001 testbench for moving_avg_filter
// =========================================================================
`timescale 1ns/1ps

module moving_avg_filter_tb;

    reg         i_clk;
    reg         i_rst_n;
    reg         i_valid;
    reg  [15:0] i_sample;
    wire        o_valid;
    wire [15:0] o_avg;

    moving_avg_filter #(
        .DATA_WIDTH(16),
        .WINDOW_LOG2(2)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_valid(i_valid),
        .i_sample(i_sample),
        .o_valid(o_valid),
        .o_avg(o_avg)
    );

    initial begin
        i_clk = 1'b0;
        forever #5 i_clk = ~i_clk;
    end

    task push_sample;
        input [15:0] val;
        begin
            @(negedge i_clk);
            i_valid  = 1'b1;
            i_sample = val;
            @(posedge i_clk);
            #1;
        end
    endtask

    initial begin
        i_rst_n  = 1'b0;
        i_valid  = 1'b0;
        i_sample = 16'd0;
        @(posedge i_clk);
        @(posedge i_clk);
        #1;
        if (o_avg !== 16'd0 || o_valid !== 1'b0) begin
            $display("FAIL: reset mismatch");
            $finish;
        end

        i_rst_n = 1'b1;
        push_sample(16'd10); // window: [10,0,0,0] -> avg = 2
        if (o_valid !== 1'b1 || o_avg !== 16'd2) begin
            $display("FAIL: step 1 expected 2, got %0d", o_avg);
            $finish;
        end
        push_sample(16'd20); // window: [20,10,0,0] -> avg = 7
        push_sample(16'd30); // window: [30,20,10,0] -> avg = 15
        push_sample(16'd40); // window: [40,30,20,10] -> avg = 25
        if (o_avg !== 16'd25) begin
            $display("FAIL: step 4 expected 25, got %0d", o_avg);
            $finish;
        end
        push_sample(16'd50); // window: [50,40,30,20] -> avg = 35
        if (o_avg !== 16'd35) begin
            $display("FAIL: step 5 expected 35, got %0d", o_avg);
            $finish;
        end

        $display("PASS: moving_avg_filter verified 4-tap sliding average");
        $finish;
    end

endmodule
