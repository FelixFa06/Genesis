`timescale 1ns/1ps
module tb_top;
    reg clk = 0, reset_n = 0;
    reg ps2_clk = 1, ps2_data = 1;
    wire [3:0] r, g, b, led;
    wire hs, vs;
    top dut(.CLK100MHZ(clk), .CPU_RESETN(reset_n),
            .PS2_CLK(ps2_clk), .PS2_DATA(ps2_data),
            .VGA_R(r), .VGA_G(g), .VGA_B(b), .VGA_HS(hs), .VGA_VS(vs), .LED(led));
    always #5 clk = ~clk;

    // Accelerated PS/2 transmission, still allowing ten SoC clocks per half bit.
    task tx_bit(input value);
        begin
            ps2_data = value;
            #400 ps2_clk = 0;
            #400 ps2_clk = 1;
        end
    endtask

    task send(input [7:0] code);
        integer j;
        begin
            tx_bit(0);
            for (j = 0; j < 8; j = j + 1) tx_bit(code[j]);
            tx_bit(~^code);
            tx_bit(1);
            #2000;
        end
    endtask

    task check_cell(input integer index, input [7:0] expected);
        begin
            if (dut.soc.text_out.cells.mem[index] !== expected) begin
                $display("FAIL cell %0d, expected %h, got %h", index, expected,
                         dut.soc.text_out.cells.mem[index]);
                $finish;
            end
        end
    endtask

    // Separate RAM instance: catch broken byte enables even if word I/O passes.
    reg [31:0] address, value;
    reg [2:0] operation;
    reg write = 0;
    reg ram_ok = 0;
    wire [31:0] data;
    dmem probe(.addr(address), .datain(value), .dataout(data), .memop(operation),
               .rdclk(clk), .wrclk(~clk), .we(write));

    task store(input [31:0] a, input [2:0] op, input [31:0] v);
        begin
            @(posedge clk); #1;
            address = a; operation = op; value = v; write = 1;
            @(negedge clk); #1 write = 0;
        end
    endtask

    task check_load(input [31:0] a, input [2:0] op, input [31:0] expected);
        begin
            address = a; operation = op;
            @(posedge clk); #1;
            if (data !== expected) begin
                $display("FAIL RAM addr=%h op=%b expected=%h got=%h", a, op, expected, data);
                $finish;
            end
        end
    endtask

    initial begin
        store(0, 2, 32'h12345678);
        store(1, 0, 32'hc1);
        store(2, 1, 32'hfedc);
        store(32'h1fffc, 2, 32'h55aaff00);
        check_load(0, 2, 32'hfedcc178);
        check_load(1, 0, 32'hffffffc1);
        check_load(1, 4, 32'hc1);
        check_load(2, 1, 32'hfffffedc);
        check_load(2, 5, 32'hfedc);
        check_load(32'h1fffc, 2, 32'h55aaff00);
        ram_ok = 1;
        $display("PASS byte lanes and signed/unsigned loads");
    end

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

    task enter;
        begin
            send(8'h5a);
            repeat (10000) @(posedge dut.clk);
        end
    endtask

    reg [31:0] sampled_ms;
    always @(negedge dut.clk)
        if (dut.soc.time_sel && dut.soc.cpu.MEM_memtoreg)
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
        #500 reset_n = 1;
        repeat (24000) @(posedge dut.clk);
        check_text(0, 0, "GENESIS");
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

        send(8'h66);
        type_text("hellx"); send(8'h66); type_text("o");
        send(8'hf0); send(8'h44);
        enter;
        check_text(3, 0, "genesis> hello ");
        check_text(4, 0, "Hello World!");
        type_text("fib 12"); enter;
        check_text(6, 0, "144 ");
        type_text("fib 0"); enter;
        check_text(8, 0, "0 ");
        type_text("fib 47"); enter;
        check_text(10, 0, "2971215073 ");
        type_text("fib 48"); enter;
        check_text(12, 0, "Usage: fib n (0..47)");
        type_text("oops"); enter;
        check_text(14, 0, "Unknown Command");
        type_text("time"); enter;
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
        enter;
        check_text(18, 0, "A ");
        type_text("game"); enter;
        check_text(21, 0, "plot> ");
        type_text("quit"); enter;
        check_text(22, 0, "genesis> ");
        // A long command tests automatic wrap and deletion across the margin.
        repeat (61) send(8'h22);
        send(8'h66); send(8'h1c);
        repeat (500) @(posedge dut.clk);
        check_text(22, 68, "xa");
        check_text(23, 0, " ");
        enter;
        check_text(24, 0, "Unknown Command");
        // Queue a new command while the CPU is clearing the whole ring.
        type_text("clear"); send(8'h5a);
        type_text("hello"); send(8'h5a);
        repeat (26000) @(posedge dut.clk);
        check_text(0, 0, "genesis> hello ");
        check_text(1, 0, "Hello World!");
        check_text(24, 0, "                ");
        // Scroll through a full ring, then preserve the last result on screen.
        for (k = 0; k < 60; k = k + 1) begin
            send(8'h5a);
            repeat (1500) @(posedge dut.clk);
        end
        type_text("fib 10"); enter;
        if (dut.soc.row_base !== 5'd3) begin
            $display("FAIL ring base %d", dut.soc.row_base); $finish;
        end
        check_text(27, 0, "genesis> fib 10");
        check_text(28, 0, "55 ");
        check_text(29, 0, "genesis> ");
        $display("PASS shift, game, wrap, backspace, queued keys, scrolling");
        reset_n = 0; #500 reset_n = 1;
        repeat (24000) @(posedge dut.clk);
        check_text(0, 0, "GENESIS");
        check_text(3, 0, "genesis> ");
        if (dut.soc.cursor !== 219 || dut.soc.key !== 0 || led !== 0) begin
            $display("FAIL warm reset"); $finish;
        end
        type_text("help"); enter;
        check_text(4, 0, "hello  time  fib n  echo text  clear  game  help");
        type_text("  fib   7 "); enter;
        check_text(7, 0, "13 ");
        type_text("fib -1"); enter;
        check_text(9, 0, "Usage: fib n (0..47)");
        type_text("game"); enter;
        check_text(12, 0, "plot> ");
        // Choose the correct plot from the timer value captured when game started.
        idx = (sampled_ms % 32) + 1;
        if (idx >= 10) type_text(8'd48 + idx / 10);
        type_text(8'd48 + idx % 10); enter;
        check_text(13, 0, "A sprout! Tries: 1");
        check_text(14, 0, "genesis> ");
        $display("PASS warm reset, help, argument validation, seed game win");
        wait (ram_ok);
        $display("GENESIS PASS");
        $finish;
    end

    initial begin
        #40000000;
        $display("FAIL timeout pc=%h", dut.soc.pc);
        $finish;
    end
endmodule
