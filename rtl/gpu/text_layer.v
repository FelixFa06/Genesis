// Lab11's 9x16 glyphs, with editing and cursor policy left to the CPU.
module text_layer(
    input clk,
    input we,
    input [11:0] waddr,
    input [7:0] wdata,
    input [9:0] x, y,
    output [11:0] rgb
);
    wire [6:0] col = x / 9;
    wire [3:0] px = x - col * 9;
    wire [11:0] addr = y[8:4] * 70 + col;
    wire [7:0] ch;
    vram cells(.clk(clk), .we(we), .waddr(waddr), .wdata(wdata),
               .raddr(addr), .rdata(ch));

    (* rom_style = "distributed" *) reg [11:0] font [0:4095];
    initial $readmemh("vga_font.txt", font);
    wire [11:0] glyph = font[{ch, y[3:0]}];
    wire [11:0] ink = (y < 16) ? 12'hfd8 : 12'h9ed;
    assign rgb = (col < 70 && glyph[px]) ? ink : 12'h123;
endmodule
