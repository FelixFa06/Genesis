`timescale 1ns/1ps
`include "adxl362_model.vh"

module tb_adxl362;
    reg clk = 0, reset = 1;
    always #20 clk = ~clk;
    wire cs_n, sclk, mosi, miso;
    wire [31:0] sample;
    reg good_id = 0, config_error = 0, ready = 1;
    reg [23:0] xyz = 24'h807ffe;
    localparam TICKS = 20, MS = 400*TICKS;
    adxl362 #(.TICKS_PER_MS(TICKS)) dut(
        .clk(clk), .reset(reset), .miso(miso), .cs_n(cs_n), .sclk(sclk),
        .mosi(mosi), .sample(sample));
    adxl362_model #(.MS(MS)) sensor(
        .reset(reset), .cs_n(cs_n), .sclk(sclk), .mosi(mosi), .miso(miso),
        .good_id(good_id), .config_error(config_error), .ready(ready), .xyz(xyz));

    integer i;
    time start_time;
    initial begin
        #100 reset = 0;
        @(negedge cs_n);
        if ($time < 10*MS || sample !== 0) $fatal(1, "power-up delay");
        wait (sample[30]);
        if (sample !== 32'h40000000) $fatal(1, "bad ID accepted");
        good_id = 1;
        wait (sensor.stage == 5);
        repeat (32) @(posedge sclk);
        if (sample !== 32'h40000000) $fatal(1, "partial sample");
        @(posedge cs_n); #1;
        if (sample !== 32'h81fe7f80) $fatal(1, "byte order or recovery");
        xyz = 24'h01ff40;
        for (i = 2; i <= 65; i = i+1) begin
            wait (sensor.stage == 5);
            @(posedge cs_n); #1;
            if (sample !== {2'b10, i[5:0], 24'h40ff01}) $fatal(1, "sequence %d", i);
        end
        ready = 0;
        start_time = $time;
        repeat (19) begin
            @(posedge cs_n); #1;
            if (sample !== 32'h8140ff01) $fatal(1, "changed without data");
        end
        @(posedge cs_n); #1;
        if (sample[31:30] !== 2'b01 || $time-start_time < 100*MS) $fatal(1, "timeout");
        start_time = $time;
        ready = 1;
        @(negedge cs_n);
        if ($time-start_time < 500*MS) $fatal(1, "early retry");
        wait (sample[31]);
        config_error = 1;
        wait (sample[30]);
        config_error = 0;
        wait (sensor.stage == 5);
        repeat (22) @(posedge sclk);
        #100 reset = 1;
        repeat (2) @(negedge clk);
        if ({cs_n,sclk,mosi,sample} !== {3'b100,32'd0}) $fatal(1, "reset during burst");
        reset = 0;
        wait (sample == 32'h8140ff01);
        $display("PASS ADXL362 SPI, atomic samples, wrap, faults, retry and reset");
        $display("GENESIS PASS");
        $finish;
    end

    initial #50000000 $fatal(1, "ADXL362 timeout");
endmodule
