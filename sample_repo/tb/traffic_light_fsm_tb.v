`timescale 1ns/1ps

module traffic_light_fsm_tb;
    reg        i_clk;
    reg        i_rst_n;
    reg        i_ped_req;
    reg        i_emergency;
    wire [2:0] o_ns_light;
    wire [2:0] o_ew_light;
    wire       o_ped_walk;

    traffic_light_fsm #(
        .GREEN_CYCLES(4),
        .YELLOW_CYCLES(2)
    ) dut (
        .i_clk(i_clk),
        .i_rst_n(i_rst_n),
        .i_ped_req(i_ped_req),
        .i_emergency(i_emergency),
        .o_ns_light(o_ns_light),
        .o_ew_light(o_ew_light),
        .o_ped_walk(o_ped_walk)
    );

    initial i_clk = 1'b0;
    always #5 i_clk = ~i_clk;

    initial begin
        i_rst_n     = 1'b0;
        i_ped_req   = 1'b0;
        i_emergency = 1'b0;
        #20;
        i_rst_n = 1'b1;
        #1;
        if (o_ns_light !== 3'b001 || o_ew_light !== 3'b100) begin
            $display("FAIL: initial state should be NS green");
            $finish;
        end

        // Request pedestrian walk while in NS green
        @(negedge i_clk);
        i_ped_req = 1'b1;
        @(negedge i_clk);
        i_ped_req = 1'b0;

        // Advance through NS green (4) + NS yellow (2) into EW green
        repeat (6) @(posedge i_clk);
        #1;
        if (o_ew_light !== 3'b001 || !o_ped_walk) begin
            $display("FAIL: expected EW green with ped walk, ew=%b ped=%b", o_ew_light, o_ped_walk);
            $finish;
        end

        // Emergency override returns to NS green
        @(negedge i_clk);
        i_emergency = 1'b1;
        @(posedge i_clk);
        #1;
        if (o_ns_light !== 3'b001) begin
            $display("FAIL: emergency override failed");
            $finish;
        end

        $display("PASS: traffic_light_fsm_tb");
        $finish;
    end
endmodule
