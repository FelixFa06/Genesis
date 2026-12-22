`timescale 1ns/1ps
// Exercise the implemented design through board pins only. The ROM, font
// and scan table used by the DUT are already baked into the routed netlist.
module tb_pins;
    reg clk = 0, ps2_clk = 1, ps2_data = 1;
    wire [3:0] r, g, b;
    wire hs, vs;
    top dut(.CLK100MHZ(clk), .CPU_RESETN(1'b1),
            .SW(12'd0), .BTNU(1'b0), .BTND(1'b0), .BTNL(1'b0), .BTNR(1'b0), .BTNC(1'b0),
            .ACL_MISO(1'b0), .ACL_CSN(), .ACL_SCLK(), .ACL_MOSI(),
            .PS2_CLK(ps2_clk), .PS2_DATA(ps2_data), .LED(),
            .VGA_R(r), .VGA_G(g), .VGA_B(b), .VGA_HS(hs), .VGA_VS(vs));
    always #5 clk = ~clk;
    `include "ps2_tasks.vh"

    task tap(input [7:0] code);
        begin
            send(code); send(8'hf0); send(code);
        end
    endtask

    initial begin
        #800000;
        tap(8'h66); // Backspace at the prompt
        tap(8'h33); tap(8'h24); tap(8'h4b); tap(8'h4b); tap(8'h22); // hellx
        tap(8'h66); tap(8'h44); tap(8'h5a); // Backspace, o, Enter
    end

    reg [11:0] font [0:4095];
    task check_row(input integer row, input [8*70-1:0] str);
        integer y, i, x;
        reg [7:0] ch;
        reg [11:0] expected;
        begin
            for (y = 0; y < 16; y = y + 1) begin
                @(posedge hs);
                #(48*40 + 20); // Back porch, then middle of first pixel
                for (i = 69; i >= 0; i = i - 1) begin
                    ch = str[i*8 +: 8];
                    if (ch != 0) for (x = 0; x < 9; x = x + 1) begin
                        expected = font[ch*16+y][x] ?
                                   (row == 0 ? 12'hfd8 : 12'h9ed) : 12'h123;
                        if ({r,g,b} !== expected) begin
                            $display("FAIL row %0d glyph %h pixel %0d,%0d expected %h got %h",
                                     row, ch, x, y, expected, {r,g,b});
                            $finish;
                        end
                        #40;
                    end
                end
            end
            $display("PASS VGA row %0d: %0s", row, str);
        end
    endtask

    initial begin
        $readmemh("vga_font.txt", font);
        #500;
        @(posedge vs);
        repeat (33) @(posedge hs);
        check_row(0, "GENESIS   /   RV32I   /   25 MHz   /   v1.1.0 ");
        check_row(1, "Try genesis for the show, god to create, or help.");
        check_row(2, "         ");
        check_row(3, "genesis> hello ");
        check_row(4, "Hello World!");
        check_row(5, "genesis> ");
        $display("GENESIS PINS PASS");
        $finish;
    end

    initial begin
        #5000000;
        $display("FAIL VGA sync timeout");
        $finish;
    end
endmodule
