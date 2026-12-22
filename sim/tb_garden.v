`timescale 1ns/1ps
module tb_garden;
    reg clk = 0, reset = 1, write = 0, born = 0;
    reg [16:0] pins = 0;
    wire [16:0] controls;
    wire [2:0] rgb;
    wire enable, high;
    reg [9:0] cmd;
    always #5 clk = ~clk;
    panel #(.MS(8)) io(.clk(clk), .reset(reset), .pins(pins), .write(write),
        .command(cmd), .sprout(born), .controls(controls), .rgb(rgb),
        .audio_enable(enable), .audio_high(high));

    reg front = 0, flip = 0, capture = 0;
    reg [9:0] x = 0, y = 0;
    reg [8:0] root_x;
    reg [7:0] kind;
    reg [1:0] season = 0, density = 0;
    reg [5:0] motion = 0;
    wire [4:0] ink;
    wire room;
    plant_sprites sprites(.clk(clk), .reset(reset), .front(front), .flip(flip),
        .season(season), .density(density), .motion(motion),
        .capture(capture), .sprout(born), .wx(root_x), .wy(9'd100), .material(kind),
        .room(room), .screen_x(x), .screen_y(y), .ink(ink));

    task add_root(input [8:0] pos, input [7:0] plant);
        begin
            root_x = pos; kind = plant; capture = 1; born = room;
            @(posedge clk); capture = 0; born = 0;
        end
    endtask
    task line(input integer row);
        begin
            @(negedge clk);
            x = 1; y = row*2-2;
            @(negedge clk); x = 0;
            repeat (1598) @(negedge clk);
            y = row*2;
        end
    endtask
    integer i, ones;
    task indicator(input [9:0] state, input [2:0] color);
        begin
            @(posedge clk); #1;
            cmd = state; write = 1;
            @(posedge clk); write = 0;
            wait (io.carrier == 0);
            #1;
            if (rgb !== color) $fatal(1, "RGB %b for state %h", rgb, state);
        end
    endtask
    initial begin
        #500000;
        $fatal(1, "garden timeout");
    end
    initial begin
        repeat (4) @(posedge clk); #1; reset = 0;
        pins = 17'h1f040;
        repeat (10) @(posedge clk);
        if (controls !== 0) $fatal(1, "button bounce");
        repeat (32) @(posedge clk);
        if (controls !== pins) $fatal(1, "panel synchronizer");
        cmd = 9'h103; write = 1;
        @(posedge clk); write = 0;
        if (!enable || io.envelope == 0) $fatal(1, "sound trigger");
        ones = 0;
        repeat (256) begin @(posedge clk); ones = ones + high; end
        if (ones <= 100 || ones >= 156 || ones == 128) $fatal(1, "PWM duty");
        pins = 0;
        repeat (40) @(posedge clk);
        if (enable || !high) $fatal(1, "mute");
        indicator(9'h001,3'b110);
        indicator(9'h003,3'b010);
        indicator(9'h007,3'b011);
        indicator(9'h00b,3'b101);
        indicator(10'h20b,3'b101);
        if (!io.winter) $fatal(1, "winter sound mode");
        indicator(10'h209,3'b110);
        if (io.bed !== 0) $fatal(1, "paused wind");
        indicator(9'h000,3'b000);

        @(posedge clk); #1;
        add_root(40,8'h6f); add_root(110,8'h7f); add_root(150,8'h5f);
        add_root(205,8'h7f);
        for (i = 4; i < 36; i = i + 1) add_root(319,8'h6f);
        if (room || ink !== 0) $fatal(1, "capacity or early display");
        flip = 1;
        @(posedge clk); #1; flip = 0; front = 1;
        line(73); // hue 2 adds two cells to the mature stalk
        x = 80; #1; if (ink !== 15) $fatal(1, "pollen %h list %d first %h target %d ram %h",
             ink,sprites.shown,sprites.roots[64],sprites.target,sprites.lines[552]);
        x = 90; #1; if (ink < 7 || ink > 14) $fatal(1, "petal");
        x = 0; #1; if (ink !== 0) $fatal(1, "edge wrap");
        line(38);
        x = 220; #1; if (ink !== 0) $fatal(1, "above treetop");
        line(39);
        x = 220; #1; if (ink < 1 || ink > 4) $fatal(1, "treetop");
        line(51);
        x = 240; #1; if (ink < 1 || ink > 4) $fatal(1, "canopy");
        line(98);
        x = 220; #1; if (ink !== 5) $fatal(1, "trunk");
        x = 300; #1; if (ink == 0) $fatal(1, "grass");
        season = 1;
        line(37);
        x = 220; #1; if (ink !== 0) $fatal(1, "early summer growth");
        density = 3;
        line(37);
        x = 220; #1; if (ink !== 2) $fatal(1, "summer crown");
        season = 2; motion = 14;
        line(51);
        x = 240; #1; if (ink !== 26) $fatal(1, "autumn red ramp");
        line(72);
        x = 240; #1; if (ink !== 26) $fatal(1, "drifting leaf");
        line(96);
        x = 66; #1; if (ink !== 12) $fatal(1, "drifting petal");
        motion = 15;
        line(96);
        x = 66; #1; if (ink !== 0) $fatal(1, "stale petal");
        season = 3;
        line(51);
        x = 240; #1; if (ink !== 0) $fatal(1, "deciduous crown");
        x = 220; #1; if (ink !== 5) $fatal(1, "bare trunk");
        x = 422; #1; if (ink !== 3) $fatal(1, "evergreen crown");
        season = 0;
        line(51);
        x = 240; #1;
        if (ink !== 3 || sprites.roots[65] !== {9'd110,8'd100,8'h7f})
            $fatal(1, "spring restoration or age");
        flip = 1;
        @(negedge clk); #1;
        if (!room || ink !== 0) $fatal(1, "stale sprites");

        // Fill all slots, then reverse the capture order. The flower must
        // cover the trunk even when it is the last sprite in the scan line.
        flip = 0; @(posedge clk); #1;
        for (i = 66; i < 100; i = i + 1) add_root(i,8'h7f);
        add_root(100,8'h7f); add_root(104,8'h6f);
        flip = 1; @(posedge clk); #1; flip = 0; front = 0;
        line(74);
        x = 200; #1; ones = ink;
        if (ones !== 12 || sprites.shown !== 36) $fatal(1, "last flower missed line budget");
        @(posedge clk); #1;
        add_root(104,8'h6f); add_root(100,8'h7f);
        for (i = 99; i >= 66; i = i - 1) add_root(i,8'h7f);
        flip = 1; @(posedge clk); #1; flip = 0; front = 1;
        line(74);
        x = 200; #1; if (ink !== ones) $fatal(1, "overlap order %h %h", ink, ones);
        $display("PASS panel, PWM, sprite capacity, clipping, petals, tree and grass");
        $display("GENESIS PASS");
        $finish;
    end
endmodule
