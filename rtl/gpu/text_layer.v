// 30 visible rows over a 32-row ring. The cursor uses a physical cell index.
module text_layer(
    input clk, we,
    input [11:0] waddr, cursor,
    input [7:0] wdata,
    input [4:0] row_base,
    input title_visible, blink,
    input [9:0] x, y,
    output covered,
    output [11:0] rgb
);
    wire [6:0] col = x / 9;
    wire [3:0] px = x - col * 9;
    wire [4:0] line_index = row_base + y[8:4];
    wire [11:0] addr = line_index * 70 + col;
    wire [7:0] ch;
    vram cells(.clk(clk), .we(we), .waddr(waddr), .wdata(wdata),
               .raddr(col < 70 ? addr : 12'b0), .rdata(ch));

    (* rom_style = "distributed" *) reg [11:0] font [0:4095];
    initial $readmemh("vga_font.txt", font);
    wire [11:0] glyph = font[{ch, y[3:0]}];
    wire underline = blink && addr == cursor && y[3:0] >= 14;
    wire [11:0] ink = (title_visible && y < 16) ? 12'hfd8 : 12'h9ed;
    assign covered = col < 70 && (underline || glyph[px]);
    assign rgb = underline ? 12'hfd8 : ink;
endmodule
