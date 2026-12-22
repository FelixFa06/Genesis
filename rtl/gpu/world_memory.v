// VGA has its own read port. The other port reads the front bank for
// physics, then reads and writes the back bank for water redistribution.
module world_memory(
    input clk, front, draw,
    input [16:0] addr,
    input [7:0] color,
    input physics, sweep,
    output [7:0] read_data,
    input [9:0] screen_x, screen_y,
    output [7:0] pixel
);
    // The raster advances on this same edge. Prefetch the next column.
    // Horizontal blanking supplies x=0 before the first pixel of every row.
    wire [8:0] next_col = screen_x == 639 ? 0 : (screen_x + 1'b1) >> 1;
    wire [16:0] scan = screen_y[8:1] * 320 + next_col;
    (* ram_style = "block" *) reg [7:0] a [0:76799];
    (* ram_style = "block" *) reg [7:0] b [0:76799];
    reg [7:0] qa, qb, pa, pb;
    wire read_b = front ^ sweep;
    always @(posedge clk) begin
        if (!front) qa <= a[scan];
        if (front) qb <= b[scan];
    end
    always @(posedge clk) begin
        if (front && draw) a[addr] <= color;
        else if (!read_b && physics) pa <= a[addr];
        if (!front && draw) b[addr] <= color;
        else if (read_b && physics) pb <= b[addr];
    end
    assign read_data = read_b ? pb : pa;
    assign pixel = front ? qb : qa;
endmodule
