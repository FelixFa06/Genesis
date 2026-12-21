`timescale 1ns/1ps
module tb_top;
    // Cold boot must work even if CPU RESET is never pressed.
    reg clk = 0, reset_n = 1;
    reg ps2_clk = 1, ps2_data = 1;
    wire [3:0] r, g, b, led;
    wire hs, vs;
    top dut(.CLK100MHZ(clk), .CPU_RESETN(reset_n),
            .PS2_CLK(ps2_clk), .PS2_DATA(ps2_data),
            .VGA_R(r), .VGA_G(g), .VGA_B(b), .VGA_HS(hs), .VGA_VS(vs), .LED(led));
    always #5 clk = ~clk;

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

    integer elapsed, idx;
    reg [7:0] digit;
    initial begin
        $readmemh("scancode.txt", codes);
        await_cursor(3, 9);
        check_text(0, 0, "GENESIS   /   RV32I   /   25 MHz   /   Phase 3");
        check_text(1, 0, "Type help for commands. Try world or world Hello World!");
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
        for (k = 3; k <= 62; k = k + 1) enter(k);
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
        type_text("help"); enter(14);
        check_text(4, 0, "hello ");
        check_text(5, 0, "time ");
        check_text(6, 0, "fib n ");
        check_text(7, 0, "echo text ");
        check_text(8, 0, "clear ");
        check_text(9, 0, "game ");
        check_text(10, 0, "demo ");
        check_text(11, 0, "create [text] ");
        check_text(12, 0, "world [text] ");
        check_text(13, 0, "help ");
        check_text(14, 0, "genesis> ");
        type_text("  fib   7 "); enter(16);
        check_text(15, 0, "13 ");
        type_text("fib -1"); enter(18);
        check_text(17, 0, "Usage: fib n (0..47)");
        type_text("game"); send(8'h5a); await_cursor(20, 6);
        check_text(20, 0, "plot> ");
        // Choose the correct plot from the timer value captured when game started.
        idx = (sampled_ms % 32) + 1;
        if (idx >= 10) type_text(8'd48 + idx / 10);
        type_text(8'd48 + idx % 10); enter(22);
        check_text(21, 0, "A sprout! Tries: 1");
        check_text(22, 0, "genesis> ");
        $display("PASS warm reset, help, argument validation, seed game win");
        // Scroll the startup prompt from row 3 to the top without clearing.
        for (k = 23; k <= 32; k = k + 1) enter(k);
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
        reset_n = 0; #500 reset_n = 1;
        await_cursor(3, 9);
        if (dut.soc.world_on || !dut.soc.text_on || dut.soc.busy) begin
            $display("FAIL GPU reset"); $finish;
        end
        type_text("world"); send(8'h5a);
        wait (dut.soc.world_on && dut.soc.graphics.physics);
        check_pixel(180, 66, 12'hfd8);
        check_pixel(240, 162, 12'h123);
        check_pixel(8, 302, 12'h5cf);
        // Queue a direction change during the first step. A frame later
        // the live bank must contain the first pass, not stale draw data.
        type_text("a");
        wait (dut.soc.graphics.physics && dut.soc.graphics.color == 1);
        check_pixel(240, 162, 12'he93);
        type_text("q"); await_cursor(4, 9);
        if (dut.soc.world_on || !dut.soc.text_on) begin
            $display("FAIL world exit"); $finish;
        end
        $display("PASS world, gravity change and return to terminal");
        $display("GENESIS PASS");
        $finish;
    end

    initial begin
        #250000000;
        $display("FAIL timeout pc=%h cursor=%d expected=%d", dut.soc.pc, dut.soc.cursor, target_cursor);
        $finish;
    end
endmodule
