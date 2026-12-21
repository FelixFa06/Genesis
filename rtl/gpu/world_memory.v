// One synchronous port per bank. The front bank scans while the other draws.
module world_memory(
    input clk, front, draw,
    input [16:0] write_addr,
    input [7:0] color,
    input [9:0] screen_x, screen_y,
    output [7:0] pixel
);
    // The raster advances on this same edge. Prefetch the next column.
    // Horizontal blanking supplies x=0 before the first pixel of every row.
    wire [8:0] next_col = screen_x == 639 ? 0 : (screen_x + 1'b1) >> 1;
    wire [16:0] scan = screen_y[8:1] * 320 + next_col;
    wire [16:0] addr_a = front ? write_addr : scan;
    wire [16:0] addr_b = front ? scan : write_addr;
    (* ram_style = "block" *) reg [7:0] a [0:76799];
    (* ram_style = "block" *) reg [7:0] b [0:76799];
    reg [7:0] qa, qb;
    always @(posedge clk) begin
        if (front && draw) a[addr_a] <= color;
        else if (!front) qa <= a[addr_a];
        if (!front && draw) b[addr_b] <= color;
        else if (front) qb <= b[addr_b];
    end
    assign pixel = front ? qb : qa;
endmodule
