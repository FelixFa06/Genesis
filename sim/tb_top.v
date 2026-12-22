`timescale 1ns/1ps
`include "adxl362_model.vh"
module tb_top;
    // Cold boot must work even if CPU RESET is never pressed.
    reg clk = 0, reset_n = 1;
    reg ps2_clk = 1, ps2_data = 1;
    wire [3:0] r, g, b, led;
    wire hs, vs;
    wire cs_n, sclk, mosi, miso;
    reg good_id = 1, ready = 1, config_error = 0;
    reg [23:0] xyz = 24'h00003e;
    reg [11:0] switches = 0;
    reg center = 0;
    wire aud_pwm, aud_sd;
    top dut(.CLK100MHZ(clk), .CPU_RESETN(reset_n),
            .SW(switches), .BTNU(1'b0), .BTND(1'b0), .BTNL(1'b0), .BTNR(1'b0), .BTNC(center),
            .AUD_SD(aud_sd), .AUD_PWM(aud_pwm),
            .ACL_CSN(cs_n), .ACL_SCLK(sclk), .ACL_MOSI(mosi), .ACL_MISO(miso),
            .PS2_CLK(ps2_clk), .PS2_DATA(ps2_data),
            .VGA_R(r), .VGA_G(g), .VGA_B(b), .VGA_HS(hs), .VGA_VS(vs), .LED(led));
    always #5 clk = ~clk;

    // Shorten only the device waits. Keep the SPI, VGA and CPU clocks intact.
    defparam dut.soc.accel.TICKS_PER_MS = 100;
    adxl362_model #(.MS(40000)) sensor(
        .reset(dut.reset), .cs_n(cs_n), .sclk(sclk), .mosi(mosi), .miso(miso),
        .good_id(good_id), .config_error(config_error), .ready(ready), .xyz(xyz));

    `include "ps2_tasks.vh"

    task check_cell(input integer index, input [7:0] expected);
        begin
            if (dut.soc.text_out.cells.mem[index] !== expected) begin
                $display("FAIL cell %0d, expected %h, got %h", index, expected,
                         dut.soc.text_out.cells.mem[index]);
                $finish;
            end
        end
    endtask

    // Right-aligned Verilog strings. Obtain make codes from the same PS/2
    // set-2 table as the keyboard, with explicit Return and Backspace codes.
    reg [7:0] codes [0:255];
    integer k;
    task type_text(input [8*80-1:0] s);
        integer n, scan;
        reg [7:0] c;
        begin
            for (n = 79; n >= 0; n = n - 1) begin
                c = s[n*8 +: 8];
                if (c != 0) begin
                    scan = 0;
                    while (scan < 128 && codes[scan] !== c) scan = scan + 1;
                    if (scan >= 128) begin
                        $display("FAIL missing scan code %h", c);
                        $finish;
                    end
                    send(scan[7:0]);
                end
            end
        end
    endtask

    task check_text(input integer row, input integer col, input [8*70-1:0] text);
        integer i, cell_idx;
        begin
            cell_idx = ((row + dut.soc.row_base) % 32) * 70 + col;
            for (i = 69; i >= 0; i = i - 1)
                if (text[i*8 +: 8] != 0) begin
                    check_cell(cell_idx, text[i*8 +: 8]);
                    cell_idx = cell_idx + 1;
                end
        end
    endtask

    // Use absolute lines so a scroll at row 29 still requires a new prompt.
    // The suite watchdog reports the pending cursor and PC on a timeout.
    integer target_cursor;
    task await_cursor(input integer line_no, input integer column);
        begin
            target_cursor = (line_no % 32) * 70 + column;
            wait (dut.soc.cursor == target_cursor);
            #1;
        end
    endtask

    task enter(input integer next_line);
        begin
            send(8'h5a);
            await_cursor(next_line, 9);
        end
    endtask

    task check_goat(input integer line_no);
        begin
            type_text("goat"); enter(line_no + 2);
            check_text(line_no + 1, 0, "Messi ");
        end
    endtask

    task check_top_prompt;
        begin
            check_text(0, 0, "genesis> ");
            // Sample an ink pixel of the lowercase g on the VGA pins.
            wait (dut.video.valid && dut.x == 3 && dut.y == 5);
            #1;
            if ({r,g,b} !== 12'h9ed) begin
                $display("FAIL top prompt expected 9ed, got %h", {r,g,b});
                $finish;
            end
        end
    endtask

    task check_pixel(input integer x, input integer y, input [11:0] expected);
        begin
            wait (dut.video.valid && dut.x == x && dut.y == y);
            #1;
            if ({r,g,b} !== expected) begin
                $display("FAIL pixel (%0d,%0d) expected %h got %h", x, y, expected, {r,g,b});
                $finish;
            end
        end
    endtask

    reg [31:0] sampled_ms;
    always @(negedge dut.clk)
        if (dut.soc.time_sel && !dut.soc.we)
            sampled_ms <= dut.soc.rdata;

    // Check the timer divider independently of the command formatter.
    integer cycles = 0;
    always @(negedge dut.clk) begin
        if (dut.reset) cycles = 0;
        else begin
            if (dut.soc.uptime !== cycles / 25000) begin
                $display("FAIL uptime %d @ %d cycles", dut.soc.uptime, cycles);
                $finish;
            end
            cycles = cycles + 1;
        end
    end

    // The ALU also drives the bus for non-loads (including LUI 0x10000).
    // Wait for the actual sample load and return to polling the keyboard.
    task await_preview;
        begin
            @(posedge dut.clk);
            while (!(dut.soc.accel_sel && dut.soc.cpu.MEM_memtoreg)) @(posedge dut.clk);
            while (!(dut.soc.key_sel && dut.soc.cpu.MEM_memtoreg)) @(posedge dut.clk);
        end
    endtask

    // Request a fresh preview with T while paused, without moving the world.
    task preview(input [23:0] axes, input [1:0] direction);
        begin
            xyz = axes;
            ready = 1;
            wait (dut.soc.accel_sample[31] &&
                  dut.soc.accel_sample[23:0] == {axes[7:0], axes[15:8], axes[23:16]});
            @(dut.soc.accel_sample[24]);
            ready = 0;
            type_text("t");
            await_preview();
            if (dut.soc.graphics.palette[53 + direction] !== 12'hfd8)
                $fatal(1, "wrong preview for %h, expected %d", axes, direction);
        end
    endtask

    task next_step(input [1:0] direction);
        begin
            @(posedge dut.soc.graphics.physics);
            #1;
            if (dut.soc.graphics.color[1:0] !== direction)
                $fatal(1, "expected gravity %d, got %d", direction, dut.soc.graphics.color);
        end
    endtask

    reg previewing = 0;
    always @(posedge dut.soc.graphics.physics or dut.soc.graphics.front)
        if (previewing) $fatal(1, "paused world advanced");

    task test_tilt;
        begin
            #1000;
            previewing = 1;
            preview(24'h000f3e, 0); // 15 counts is below the threshold.
            preview(24'h000f3e, 0);
            preview(24'h0b103e, 0); // Axis difference of five.
            preview(24'h0b103e, 0);
            preview(24'h0a103e, 0); // First qualifying sample.
            type_text("t");          // Same sequence must not count twice.
            await_preview();
            if (dut.soc.graphics.palette[53] !== 12'hfd8) $fatal(1, "duplicate sample");
            preview(24'h0a103e, 1);
            type_text("a");
            wait (dut.soc.graphics.palette[57] == 12'h567);
            if (dut.soc.graphics.palette[54] !== 12'hfd8) $fatal(1, "manual mode");
            ready = 1;
            xyz = 24'h80003e;
            // A whole preview period with new samples must leave WASD in charge.
            await_preview();
            if (dut.soc.graphics.palette[54] !== 12'hfd8) $fatal(1, "lost manual lock");
            type_text("t");
            wait (dut.soc.graphics.palette[57] == 12'h5df);
            wait (dut.soc.graphics.palette[55] == 12'hfd8);
            // Ink on glyph row 2 of W and T, doubled in both axes.
            check_pixel(420, 6, 12'hfd8);
            check_pixel(512, 6, 12'h5df);
            config_error = 1;
            wait (dut.soc.graphics.palette[57] == 12'hf83);
            config_error = 0;
            xyz = 24'h00e03e;
            wait (dut.soc.graphics.palette[57] == 12'h5df);
            if (dut.soc.graphics.palette[55] !== 12'hfd8) $fatal(1, "lost direction on fault");
            $display("PASS tilt command, dead zones, preview, manual lock and recovery");
            previewing = 0;
            type_text(" ");
            next_step(2); // First step uses the paused preview.
            next_step(3);
            xyz = 24'h20003e;
            next_step(3);
            next_step(0);
            xyz = 24'h00203e;
            next_step(0);
            next_step(1);
            type_text("w1");
            next_step(2);
            wait (dut.soc.graphics.palette[53] == 12'hfd8);
            if (dut.soc.graphics.palette[57] !== 12'h567) $fatal(1, "scene lost manual mode");
            $display("PASS all tilt STEP directions, resume and scene change");
        end
    endtask

    integer elapsed, idx, wet_start;
    reg [7:0] digit;
    initial begin
        $readmemh("scancode.txt", codes);
        await_cursor(3, 9);
        check_text(0, 0, "GENESIS   /   RV32I   /   25 MHz   /   v1.1.0 ");
        check_text(1, 0, "Try genesis for the show, god to create, or help.");
        check_text(3, 0, "genesis> ");
        check_cell(2239, " ");
        wait (dut.video.valid && dut.x == 3 && dut.y == 2);
        #1;
        if ({r,g,b} !== 12'hfd8 || {hs,vs} !== 2'b11) begin
            $display("FAIL first G pixel"); $finish;
        end
        wait (!dut.video.valid);
        #1;
        if ({r,g,b} !== 0) begin
            $display("FAIL blanking"); $finish;
        end
        $display("PASS C startup, prompt, VGA glyph and blanking");

        send(8'h66); send(8'hf0); send(8'h66);
        type_text("hellx"); await_cursor(3, 14);
        check_text(3, 0, "genesis> hellx");
        send(8'h66); send(8'hf0); send(8'h66);
        await_cursor(3, 13);
        check_text(3, 0, "genesis> hell ");
        type_text("o");
        send(8'hf0); send(8'h44);
        send(8'h5a); send(8'hf0); send(8'h5a);
        await_cursor(5, 9);
        check_text(3, 0, "genesis> hello ");
        check_text(4, 0, "Hello World!");
        if ($test$plusargs("quick")) begin
            check_goat(5);
            $display("GENESIS PASS");
            $finish;
        end
        type_text("fib 12");
        send(8'he0); send(8'h5a);
        send(8'he0); send(8'hf0); send(8'h5a);
        await_cursor(7, 9);
        check_text(6, 0, "144 ");
        type_text("fib 0"); enter(9);
        check_text(8, 0, "0 ");
        type_text("fib 47"); enter(11);
        check_text(10, 0, "2971215073 ");
        type_text("fib 48"); enter(13);
        check_text(12, 0, "Usage: fib n (0..47)");
        type_text("oops"); enter(15);
        check_text(14, 0, "Unknown Command");
        type_text("time"); enter(17);
        idx = 16 * 70;
        elapsed = 0;
        digit = dut.soc.text_out.cells.mem[idx];
        while (digit >= "0" && digit <= "9" && idx < 16 * 70 + 10) begin
            elapsed = elapsed * 10 + digit - "0";
            idx = idx + 1;
            digit = dut.soc.text_out.cells.mem[idx];
        end
        if (elapsed == 0 || elapsed !== sampled_ms) begin
            $display("FAIL time expected %d got %d", sampled_ms, elapsed); $finish;
        end
        check_text(16, idx - 16*70, " ms");
        $display("PASS hello, fib, unknown command, millisecond uptime");

        type_text("echo ");
        send(8'h12); send(8'h1c); send(8'hf0); send(8'h1c);
        send(8'hf0); send(8'h12);
        enter(19);
        check_text(18, 0, "A ");
        type_text("game"); send(8'h5a); await_cursor(21, 6);
        check_text(21, 0, "plot> ");
        type_text("quit"); enter(22);
        check_text(22, 0, "genesis> ");
        // A long command tests automatic wrap and deletion across the margin.
        repeat (61) send(8'h22);
        await_cursor(23, 0);
        send(8'h66); await_cursor(22, 69);
        send(8'h1c); await_cursor(23, 0);
        check_text(22, 68, "xa");
        check_text(23, 0, " ");
        enter(25);
        check_text(24, 0, "Unknown Command");
        // Queue a new command while the CPU is clearing the whole ring.
        type_text("clear"); send(8'h5a);
        type_text("hello"); send(8'h5a);
        await_cursor(2, 9);
        check_text(0, 0, "genesis> hello ");
        check_text(1, 0, "Hello World!");
        check_text(24, 0, "                ");
        check_top_prompt();
        $display("PASS normal prompt color after clear");
        // Scroll through a full ring, then preserve the last result on screen.
        check_goat(2);
        for (k = 5; k <= 62; k = k + 1) enter(k);
        type_text("fib 10"); enter(64);
        if (dut.soc.row_base !== 5'd3) begin
            $display("FAIL ring base %d", dut.soc.row_base); $finish;
        end
        check_text(27, 0, "genesis> fib 10");
        check_text(28, 0, "55 ");
        check_text(29, 0, "genesis> ");
        $display("PASS shift, game, wrap, backspace, queued keys, scrolling");
        reset_n = 0; #500 reset_n = 1;
        await_cursor(3, 9);
        check_text(0, 0, "GENESIS");
        check_text(3, 0, "genesis> ");
        if (dut.soc.cursor !== 219 || dut.soc.key !== 0 || led !== 0) begin
            $display("FAIL warm reset"); $finish;
        end
        type_text("help"); enter(15);
        check_text(4, 0, "hello ");
        check_text(5, 0, "time ");
        check_text(6, 0, "fib n ");
        check_text(7, 0, "echo text ");
        check_text(8, 0, "clear ");
        check_text(9, 0, "game ");
        check_text(10, 0, "demo ");
        check_text(11, 0, "create [text] ");
        check_text(12, 0, "world [text]   genesis [text]   god ");
        check_text(13, 0, "tilt ");
        check_text(14, 0, "help ");
        check_text(15, 0, "genesis> ");
        type_text("  fib   7 "); enter(17);
        check_text(16, 0, "13 ");
        type_text("fib -1"); enter(19);
        check_text(18, 0, "Usage: fib n (0..47)");
        type_text("game"); send(8'h5a); await_cursor(21, 6);
        check_text(21, 0, "plot> ");
        // Choose the correct plot from the timer value captured when game started.
        idx = (sampled_ms % 32) + 1;
        if (idx >= 10) type_text(8'd48 + idx / 10);
        type_text(8'd48 + idx % 10); enter(23);
        check_text(22, 0, "A sprout! Tries: 1");
        check_text(23, 0, "genesis> ");
        $display("PASS warm reset, help, argument validation, seed game win");
        // Scroll the startup prompt from row 3 to the top without clearing.
        for (k = 24; k <= 32; k = k + 1) enter(k);
        check_top_prompt();
        $display("PASS normal prompt color after scrolling the title away");

        type_text("create g"); send(8'h5a);
        wait (dut.soc.world_on && !dut.soc.text_on);
        // Centered 2x glyph, then 2x raster scaling. g has ink at (3,5).
        check_pixel(0, 0, 12'h112);
        check_pixel(314, 228, 12'hfd8);
        check_pixel(317, 231, 12'hfd8);
        check_pixel(639, 479, 12'h112);
        type_text("q"); await_cursor(33, 9);
        if (dut.soc.world_on || !dut.soc.text_on) begin
            $display("FAIL terminal restore"); $finish;
        end
        $display("PASS create, glyph scaling and return to prompt");

        type_text("demo"); send(8'h5a);
        wait (dut.soc.world_on && !dut.soc.text_on);
        check_pixel(0, 0, 12'h236);
        check_pixel(434, 224, 12'hffc);
        type_text(" ");
        wait (dut.soc.world_on && dut.soc.text_on);
        check_pixel(0, 0, 12'h236);
        check_pixel(3, 5, 12'h9ed);
        $display("PASS landscape, double buffering and live text overlay");
        ready = 0;
        reset_n = 0; #500 reset_n = 1;
        await_cursor(3, 9);
        if (dut.soc.world_on || !dut.soc.text_on || dut.soc.busy) begin
            $display("FAIL GPU reset"); $finish;
        end
        type_text("tilt"); enter(5);
        check_text(4, 0, "waiting ");
        wait (dut.soc.accel_sample[30]);
        good_id = 0;
        type_text("tilt"); enter(7);
        check_text(6, 0, "fault ");
        type_text("world"); send(8'h5a);
        wait (dut.soc.world_on);
        check_pixel(60, 324, 12'h899); // first ledge in 1Sand
        if (dut.soc.graphics.palette[60] !== 12'hfd8) $fatal(1, "sand should start paused");
        send(8'h26); // 3Mix
        wait (dut.soc.world_on && dut.soc.graphics.physics);
        if (dut.soc.graphics.palette[57] !== 12'hf83) $fatal(1, "fault indicator");
        check_pixel(180, 66, 12'hfd8);
        check_pixel(240, 162, 12'h123);
        check_pixel(8, 302, 12'h5cf);
        // Queue a direction change during the first step. A frame later
        // the live bank must contain the first pass, not stale draw data.
        type_text("a");
        wait (dut.soc.graphics.physics && dut.soc.graphics.color == 1);
        check_pixel(240, 162, 12'he93);
        type_text("q"); await_cursor(8, 9);
        if (dut.soc.world_on || !dut.soc.text_on) begin
            $display("FAIL world exit"); $finish;
        end
        $display("PASS world, gravity change and return to terminal");
        good_id = 1;
        ready = 1;
        xyz = 24'h8018fd;
        wait (dut.soc.accel_sample[31]);
        ready = 0;
        type_text("tilt"); enter(10);
        check_text(9, 0, "X=-128 Y=24 Z=-3 seq=1 ");
        ready = 1;
        xyz = 24'h00003e;
        type_text("world g"); send(8'h5a);
        wait (dut.soc.world_on);
        test_tilt();
        type_text("q"); await_cursor(11, 9);
        xyz = 24'h00003e;
        type_text("genesis g"); send(8'h5a);
        wait (dut.soc.world_on && dut.soc.graphics.sky);
        check_pixel(0, 160, 12'h134); // blue-green title sky
        check_pixel(320, 170, 12'hfd8); // seed in title emblem
        type_text(" ");
        @(dut.soc.graphics.front);
        #1000;
        previewing = 1;
        check_pixel(0, 40, 12'h535); // spring dawn
        check_pixel(308, 154, 12'hca8); // dawn light on 4x g
        type_text("fg");
        wait (dut.soc.graphics.palette[58] == 12'h5cf &&
              dut.soc.graphics.palette[59] == 12'hcf6);
        previewing = 0;
        type_text(" ");
        next_step(0);
        if (dut.soc.graphics.color[4:2] !== 3) $fatal(1, "missing sow or rain");
        // Queue sunrise during STEP. Include the following palette refresh,
        // wet physics and PRESENT request in one complete VGA frame budget.
        type_text("n");
        @(dut.soc.graphics.front);
        wet_start = cycles;
        next_step(0);
        if (dut.soc.graphics.color[4:2] !== 1) $fatal(1, "sow not one-shot");
        if (dut.soc.graphics.body_x !== 38) $fatal(1, "running sunrise preview");
        type_text("4");
        wait (dut.soc.graphics.sweep);
        wait (dut.soc.graphics.state == dut.soc.graphics.PRESENT);
        if (cycles - wet_start >= 420000) $fatal(1, "wet frame missed PRESENT");
        $display("PASS wet frame with palette refresh: %0d clocks to PRESENT", cycles - wet_start);
        @(dut.soc.graphics.front); // finish the in-flight STEP
        @(dut.soc.graphics.front); // new Garden
        #1;
        if (dut.soc.graphics.palette[58] !== 12'h9ed ||
            dut.soc.graphics.palette[60] !== 12'hfd8) $fatal(1, "garden reset");
        previewing = 1;
        if (dut.soc.graphics.body_x !== 180 || dut.soc.graphics.season !== 0 ||
            dut.soc.graphics.palette[16] !== 12'hfd8) $fatal(1, "spring noon");
        type_text("nnnn");
        wait (dut.soc.graphics.stars == 3 && dut.soc.graphics.moon);
        if (dut.soc.graphics.palette[16] === 12'hfd8 ||
            dut.soc.graphics.palette[60] !== 12'hfd8) $fatal(1, "night lighting and HUD");
        type_text("fccc");
        wait (dut.soc.graphics.season == 3 && dut.soc.board.winter);
        if (!dut.soc.graphics.moon || dut.soc.graphics.weather !== 1 ||
            dut.soc.graphics.palette[61] !== 12'h5cf || dut.soc.graphics.motion !== 0)
            $fatal(1, "paused winter preview");
        type_text("n");
        wait (!dut.soc.graphics.moon && dut.soc.graphics.body_x == 0);
        previewing = 0;
        type_text("q"); await_cursor(12, 9);
        if (dut.soc.world_on || dut.soc.graphics.sky || dut.soc.graphics.atmosphere ||
            dut.soc.graphics.season != 0) $fatal(1, "sky leaked");
        $display("PASS prologue, Garden, paused rain, one-shot sowing and exit");
        switches = 8'h44; // audio on, tree tool, time stopped
        type_text("god"); send(8'h5a);
        wait (dut.soc.graphics.pointer);
        check_pixel(562,6,12'h899); // S of Snow in the last tool slot
        check_pixel(320,340,12'hfff);
        check_pixel(622,450,12'h9ed); // final t of Q:Exit
        if (!aud_sd) $fatal(1, "audio disabled");
        wait (aud_pwm === 1'b0);
        wait (aud_pwm === 1'bz);
        center = 1;
        next_step(0);
        if (dut.soc.graphics.color !== 8'ha0 || dut.soc.graphics.ch !== 8'h43)
            $fatal(1, "tree placement");
        center = 0;
        @(dut.soc.graphics.front);
        type_text("d");
        wait (dut.soc.graphics.cx == 164);
        check_pixel(320,340,12'hf96);
        previewing = 1;
        switches = 12'hd44; // paused at slow speed, move season dial to winter
        wait (dut.soc.graphics.season == 3 && dut.soc.board.winter);
        if (dut.soc.graphics.cx !== 164 || dut.soc.graphics.motion !== 0 ||
            dut.soc.controls[16:13] !== 4'hd) $fatal(1, "switch mapping");
        switches = 12'hd67; // snow tool and heavy snowfall
        wait (dut.soc.graphics.palette[58] == 12'hfd8 &&
              dut.soc.graphics.palette[194] == 12'h5df);
        previewing = 0;
        center = 1;
        repeat (2) begin
            next_step(0);
            if (dut.soc.graphics.color !== 8'ha0 || dut.soc.graphics.ch !== 8'hb0)
                $fatal(1, "held snow brush");
        end
        center = 0;
        @(dut.soc.graphics.front);
        type_text("7e");
        next_step(0);
        if (dut.soc.graphics.ch !== 0 || dut.soc.graphics.palette[57] !== 12'hfd8)
            $fatal(1, "eraser selection");
        @(dut.soc.graphics.front); #1; // Let the flip monitor sample the edit first.
        previewing = 1;
        type_text("c");
        wait (dut.soc.graphics.season == 0 && !dut.soc.board.winter);
        if (dut.soc.graphics.palette[61] !== 12'h5df ||
            dut.soc.graphics.palette[194] !== 12'h112) $fatal(1, "storm indicator");
        previewing = 0;
        switches = 12'hd6c;
        next_step(0);
        if (dut.soc.graphics.color !== 8'h44 || dut.soc.graphics.season !== 0)
            $fatal(1, "storm switch or held dial overrode keyboard");
        type_text("q"); await_cursor(13,9);
        if (aud_sd || aud_pwm !== 1'bz || dut.soc.graphics.pointer)
            $fatal(1, "creator exit");
        $display("PASS god, PWM, tree, pointer, held snow brush, eraser and storm");
        $display("GENESIS PASS");
        $finish;
    end

    initial begin
        #1100000000;
        $display("FAIL timeout pc=%h cursor=%d expected=%d", dut.soc.pc, dut.soc.cursor, target_cursor);
        $finish;
    end
endmodule
