`timescale 1ns/1ps
module tb_gpu;
    reg clk = 0, reset = 1, we = 0, frame_start = 0;
    reg [1:0] regno;
    reg [31:0] data;
    reg [9:0] x = 0, y = 0;
    wire busy, world_on, text_on;
    wire [11:0] rgb;
    gpu dut(.clk(clk), .reset(reset), .we(we), .regno(regno), .data(data),
            .busy(busy), .frame_start(frame_start), .screen_x(x), .screen_y(y),
            .world_on(world_on), .text_on(text_on), .rgb(rgb));
    always #20 clk = !clk;

    task store(input [1:0] r, input [31:0] value);
        begin
            @(posedge clk); we = 1; regno = r; data = value;
            @(posedge clk); we = 0;
        end
    endtask

    task draw(input [31:0] pos, arg, cmd);
        begin
            store(1, pos); store(2, arg); store(0, cmd);
            wait (!busy);
        end
    endtask

    task present;
        begin
            store(0, 'h104);
            frame_start = 1;
            @(posedge clk); #1; frame_start = 0;
        end
    endtask

    integer writes = 0, i, seeds, drops, clocks, storm_drops;
    always @(posedge clk) if (dut.draw) begin
        writes = writes + 1;
        if (dut.write_addr >= 76800) $fatal(1, "address overflow");
    end

    initial begin
        #115000000;
        $fatal(1, "GPU timeout");
    end

    initial begin
        repeat (2) @(posedge clk);
        reset = 0;
        store(3, 32'h0001_0123);
        store(3, 32'h0002_0fed);
        draw(0, {16'd240,16'd320}, 'h101);
        if (writes != 76800) $fatal(1, "clear size");
        draw(0, {16'd2,16'd0}, 'h201);
        draw(320, {16'd2,16'd1}, 'h201);
        draw({16'd239,16'd318}, {16'd9,16'd6}, 'h201);
        if (writes != 76802 || dut.mem.b[76797] !== 1 ||
            dut.mem.b[76798] !== 2 || dut.mem.b[76799] !== 2)
            $fatal(1, "rectangle clipping");

        // Reverse, steep, horizontal, single point and offscreen lines.
        draw({16'd2,16'd5}, 1, 'h202);
        draw({16'd4,16'd9}, 11, 'h202);
        draw(320, 317, 'h202);
        draw(17, 17, 'h202);
        if (writes != 76816 || dut.mem.b[1] !== 2 || dut.mem.b[325] !== 1 ||
            dut.mem.b[323] !== 2 || dut.mem.b[645] !== 2 ||
            dut.mem.b[650] !== 2 || dut.mem.b[11] !== 2 ||
            dut.mem.b[17] !== 2 || dut.mem.b[319] !== 2 || dut.mem.b[320] !== 1)
            $fatal(1, "line coverage");
        draw(20, 0, 32'h0047_0203); // 1x G
        if (dut.mem.b[20] !== 1 || dut.mem.b[663] !== 2)
            $fatal(1, "transparent glyph");

        store(0, 'h104);
        store(0, 'h101);
        if (!busy || world_on || dut.front) $fatal(1, "early swap");
        frame_start = 1;
        @(posedge clk); #1; frame_start = 0;
        if (busy || !world_on || text_on || !dut.front) $fatal(1, "missed swap");
        // Inputs are the PREVIOUS VGA coordinate at the RAM read edge.
        x = 0; @(posedge clk); #1; if (rgb !== 12'h123) $fatal(1, "column 1");
        x = 1; @(posedge clk); #1; if (rgb !== 12'hfed) $fatal(1, "column 2");
        x = 2; @(posedge clk); #1; if (rgb !== 12'hfed) $fatal(1, "column 3");
        draw(1, {16'd1,16'd1}, 'h101);
        if (dut.mem.a[1] !== 1 || rgb !== 12'hfed) $fatal(1, "front corrupted");
        // 4x G has ink on glyph row 2 columns 3..6, each covering 4x4 cells.
        draw(0, {16'd16,16'd36}, 32'h0000_0a01);
        draw(0, 0, 32'h0247_2a03);
        if (dut.mem.a[8*320 + 12] !== 8'h2a ||
            dut.mem.a[11*320 + 27] !== 8'h2a ||
            dut.mem.a[7*320 + 12] === 8'h2a ||
            dut.mem.a[8*320 + 11] === 8'h2a ||
            dut.mem.a[11*320 + 28] === 8'h2a)
            $fatal(1, "4x glyph scaling");
        $display("PASS GPU clipping, lines, mask, palette, scaling and flip");
        if ($test$plusargs("quick")) begin
            $display("GENESIS PASS");
            $finish;
        end
        store(3, 32'h0081_0456);
        store(3, 32'h0082_0789);
        draw({16'd16,16'd0}, {16'd17,16'd1}, 'h01);
        draw({16'd32,16'd1}, {16'd1,16'd1}, 'h201);
        store(0, 'h504);
        frame_start = 1;
        @(posedge clk); #1; frame_start = 0;
        x = 0; y = 32; @(posedge clk); #1;
        if (rgb !== 12'h456) $fatal(1, "sky band 1");
        y = 64; @(posedge clk); #1;
        if (rgb !== 12'h789) $fatal(1, "sky band 2");
        x = 1; @(posedge clk); #1;
        if (rgb !== 12'hfed) $fatal(1, "sky covered material");
        // ARG + ENVIRONMENT must leave the brush origin and both banks alone.
        store(3, 32'h00e3_0ffc);
        store(2, {16'd32,16'd20});
        store(0, 'h07);
        x = 0; @(posedge clk); #1;
        if (rgb !== 12'hffc || dut.front || dut.x0 !== 1 || dut.y0 !== 32)
            $fatal(1, "live sun or origin");
        x = 1; @(posedge clk); #1;
        if (rgb !== 12'hfed || dut.mem.a[32*320] !== 0 || dut.mem.a[32*320+1] !== 2)
            $fatal(1, "decoration contaminated world");
        x = 160; y = 92;
        store(2, {16'd46,16'd100});
        store(0, 'h07);
        if (dut.backdrop !== 8'he5) $fatal(1, "cloud did not eclipse sun");
        store(0, (512 << 12) | 7);
        if (dut.backdrop !== 8'he3) $fatal(1, "cloud did not drift");
        x = 164;
        store(0, (1 << 25) | (512 << 12) | 7);
        if (dut.backdrop !== 8'he2) $fatal(1, "moon silhouette");
        x = 0; y = 0;
        store(0, (3 << 23) | 7);
        if (dut.backdrop !== 8'he1) $fatal(1, "night star");
        store(0, (3 << 23) | (1 << 26) | 7);
        if (dut.backdrop !== 8'h80) $fatal(1, "rain did not obscure star");
        // Build a dry front bank, including a wall across half the source.
        draw(0, {16'd240,16'd320}, 'h01);
        draw({16'd19,16'd0}, {16'd1,16'd160}, 'h3001);
        store(0, 'h104);
        frame_start = 1;
        @(posedge clk); #1; frame_start = 0;
        store(0, 'hc05); // sow and rain, gravity down
        clocks = 0;
        while (busy) begin
            @(posedge clk);
            clocks = clocks + 1;
        end
        if (clocks > 349954 || !dut.front) $fatal(1, "STEP budget or front changed");
        seeds = 0;
        drops = 0;
        for (i = 0; i < 76800; i = i + 1) begin
            if (i >= 19*320 && i < 19*320+160) begin
                if (dut.mem.b[i] !== 8'h30 || dut.mem.a[i] !== 8'h30)
                    $fatal(1, "source overwrote rock");
            end else begin
                if (dut.mem.b[i] !== 0) $fatal(1, "STEP damaged front");
                case (dut.mem.a[i])
                    8'h00: ;
                    8'h40: seeds = seeds + 1;
                    8'h21: drops = drops + 1;
                    default: $fatal(1, "unexpected particle");
                endcase
            end
        end
        if (!seeds || !drops) $fatal(1, "empty source");
        $display("PASS sky bands and isolated wet STEP: %0d clocks, %0d seeds, %0d drops",
                 clocks, seeds, drops);
        // A frozen brush should copy the live scene and change only its footprint.
        draw({16'd19,16'd159}, 0, 'h10a005);
        if (dut.mem.a[19*320+159] !== 8'h30 || dut.mem.a[18*320+160] !== 8'h10 ||
            dut.mem.a[17*320+160] !== 0 || dut.mem.a[19*320+164] !== 0 ||
            dut.mem.b[18*320+160] !== 0 || dut.engine.phase !== 1)
            $fatal(1, "frozen brush boundary or stale bank");
        $display("PASS frozen brush, rock, HUD and phase protection");
        // Same dry front and wall. The stronger source must emit more drops
        // for this deterministic LFSR sequence, without sowing or editing.
        store(0, 'h4405);
        wait (!busy);
        storm_drops = 0;
        for (i = 0; i < 76800; i = i + 1) begin
            if (i >= 19*320 && i < 19*320+160) begin
                if (dut.mem.a[i] !== 8'h30) $fatal(1, "storm hit rock");
            end else if (dut.mem.a[i] === 8'h21) storm_drops = storm_drops + 1;
            else if (dut.mem.a[i] !== 0) $fatal(1, "unexpected storm material");
        end
        if (storm_drops <= drops) $fatal(1, "storm did not intensify");
        $display("PASS storm: %0d drops on the same dry front", storm_drops);
        store(0, 'h307); // Winter, strong precipitation. The front is still dry.
        store(0, 'h4405);
        clocks = 0;
        while (busy) begin
            @(posedge clk); clocks = clocks + 1;
            if (dut.sweep) $fatal(1, "snow started water pass");
        end
        drops = 0;
        for (i = 0; i < 76800; i = i + 1) begin
            if (i >= 19*320 && i < 19*320+160) begin
                if (dut.mem.a[i] !== 8'h30) $fatal(1, "snow overwrote rock");
            end else begin
                if (dut.mem.b[i] !== 0) $fatal(1, "snow changed front");
                if (dut.mem.a[i] === 8'hb0 && i/320 == 19) drops = drops + 1;
                else if (dut.mem.a[i] !== 0) $fatal(1, "winter source");
            end
        end
        if (!drops || clocks > 175330 || dut.plants.pending != 0)
            $fatal(1, "snow count, pass budget or false root");
        store(0, 'h405);
        wait (!busy);
        storm_drops = drops;
        drops = 0;
        for (i = 19*320+160; i < 20*320; i = i + 1)
            if (dut.mem.a[i] === 8'hb0) drops = drops + 1;
        if (drops >= storm_drops) $fatal(1, "snow intensity");
        draw({16'd30,16'd100}, 0, 'h10e405); // Frozen brush with precipitation enabled
        for (i = 19*320+160; i < 20*320; i = i + 1)
            if (dut.mem.a[i] !== 0) $fatal(1, "frozen snowfall");
        if (dut.mem.a[30*320+100] !== 8'h10) $fatal(1, "winter paint");
        $display("PASS winter source and frozen painting");

        // Creator walkthrough: seed and water at the same paused pointer.
        draw(0, {16'd240,16'd320}, 'h01);
        draw({16'd199,16'd0}, {16'd41,16'd320}, 'h1001);
        // A second, unsupported flower on the same alignment must survive the
        // paused edits and release its slot when the new flower sprouts.
        draw({16'd196,16'd80}, {16'd1,16'd1}, 'h6001);
        present();
        draw({16'd198,16'd160}, 0, 'h42a005);
        present();
        draw({16'd198,16'd160}, 0, 'h20a005);
        present();
        if (dut.mem.a[198*320+160] !== 8'h42 || dut.mem.a[198*320+161] !== 8'h20)
            $fatal(1, "watering displaced seed");
        store(0, 'h05);
        wait (!busy);
        if (dut.mem.b[198*320+160] !== 8'h60 || dut.mem.b[196*320+80] !== 8'h42 ||
            dut.mem.a[196*320+80] !== 8'h60 || dut.plants.shown !== 1)
            $fatal(1, "germination or early sprite flip");
        present();
        if (dut.plants.shown !== 1 || dut.plants.reserved !== 1 ||
            dut.plants.roots[64] !== {9'd160,8'd198,8'h60})
            $fatal(1, "missing flower or stale wilted sprite");
        draw({16'd198,16'd160}, 0, 'ha005);
        present();
        if (dut.plants.shown !== 0) $fatal(1, "erased flower still visible");
        $display("PASS plant, water, resume, present and erase");
        $display("GENESIS PASS");
        $finish;
    end
endmodule
