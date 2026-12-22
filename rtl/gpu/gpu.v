// One command in flight. Parameters stay frozen until the final write or flip.
module gpu(
    input clk, reset, we,
    input [1:0] regno,
    input [31:0] data,
    output busy, sprout,
    input frame_start,
    input [9:0] screen_x, screen_y,
    output reg world_on, text_on,
    output [11:0] rgb
);
    localparam IDLE = 0, FILL = 1, LINE = 2, GLYPH = 3, PRESENT = 4, STEP = 5, POINTER = 6;
    localparam ENVIRONMENT = 7;
    reg [2:0] state;
    assign busy = state != IDLE;

    reg [9:0] x0, y0, arg_x, arg_y; // extent for FILL, endpoint for LINE
    reg [9:0] x, y;
    reg [7:0] color, ch;
    reg [1:0] zoom; // 0..3 shift the glyph and its ink by 1x..8x.
    reg front, sky;
    reg [11:0] palette [0:255];
    wire [7:0] pixel;
    reg atmosphere, moon;
    reg [8:0] body_x, body_y;
    reg [10:0] motion;
    reg [1:0] season, density, stars, weather;
    reg pointer;
    reg [8:0] cx, cy;
    wire [8:0] px = screen_x[9:1], py = screen_y[9:1];
    wire [7:0] backdrop;
    sky_layer sky_art(.x(px), .y(py), .body_x(body_x), .body_y(body_y),
        .motion(motion), .stars(stars), .weather(weather), .season(season),
        .moon(moon), .enabled(atmosphere && sky), .ink(backdrop));
    wire [7:0] ink = sky && pixel == 0 ? backdrop : pixel;
    wire [8:0] ax = px < cx ? cx - px : px - cx;
    wire [8:0] ay = py < cy ? cy - py : py - cy;
    wire mark = pointer && py >= 18 && py < 222 &&
                ((ax == 5 && ay >= 3 && ay <= 5) || (ay == 5 && ax >= 3 && ax <= 5) ||
                 (pixel == 0 && ((ax == 0 && ay <= 1) || (ay == 0 && ax <= 1))));
    wire outline = pointer && py >= 18 && py < 222 &&
                   ((ax == 6 && ay >= 3 && ay <= 6) || (ay == 6 && ax >= 3 && ax <= 6));
    wire [4:0] sprite;
    wire [7:0] plant_ink = {sprite[4] ? 4'hd : 4'ha, sprite[3:0]};
    assign rgb = mark ? 12'hfff : outline ? 12'h113 :
                 palette[sprite != 0 && pixel[7:4] != 3 ? plant_ink : ink];

    // FILL and GLYPH share the row walk. Transparent font bits skip writes.
    (* rom_style = "distributed" *) reg [11:0] font [0:4095];
    initial $readmemh("vga_font.txt", font);
    wire [9:0] u = x - x0;
    wire [9:0] v = y - y0;
    wire [3:0] row = v >> zoom;
    wire [3:0] col = u >> zoom;
    wire [11:0] mask = font[{ch, row}];
    wire [9:0] width  = state == GLYPH ? (10'd9 << zoom) : arg_x;
    wire [9:0] height = state == GLYPH ? (10'd16 << zoom) : arg_y;

    // All-octant Bresenham. Both axes can step on the same cycle.
    wire signed [12:0] dx = x0 < arg_x ? arg_x - x0 : x0 - arg_x;
    wire signed [12:0] dy = y0 < arg_y ? arg_y - y0 : y0 - arg_y;
    reg signed [12:0] err;
    wire step_x = (err <<< 1) >= -dy;
    wire step_y = (err <<< 1) <=  dx;
    wire inside_world = x < 320 && y < 240;
    wire draw = inside_world && (state == FILL || state == LINE ||
                                 (state == GLYPH && mask[col]));
    wire [16:0] write_addr = y * 320 + x;
    wire physics = state == STEP;
    wire [16:0] phys_addr;
    wire [7:0] phys_in, phys_out;
    wire phys_write, phys_done, sweep;
    wire [8:0] wx, wy;
    wire room;
    plant_sprites plants(.clk(clk), .reset(reset), .front(front),
        .season(season), .density(density), .motion(motion[5:0]),
        .flip(state == PRESENT && frame_start), .sprout(sprout), .room(room),
        .capture(physics && phys_write && !sweep), .wx(wx), .wy(wy), .material(phys_out),
        .screen_x(screen_x), .screen_y(screen_y), .ink(sprite));
    physics_engine engine(.clk(clk), .reset(reset), .run(physics), .gravity(color[1:0]),
                          .winter(season == 3),
                          .rain(color[2]), .sow(color[3]), .grow(color[4]),
                          .frozen(color[5]), .storm(color[6]), .paint(color[7]),
                          .brush_x(x0[8:0]), .brush_y(y0[8:0]), .material(ch),
                          .wx(wx), .wy(wy), .room(room), .sprout(sprout),
                          .read_data(phys_in), .addr(phys_addr), .write_en(phys_write),
                          .write_data(phys_out), .done(phys_done), .sweep(sweep));
    world_memory mem(.clk(clk), .front(front), .draw((draw || phys_write) && !reset),
                     .addr(physics ? phys_addr : write_addr), .physics(physics), .sweep(sweep),
                     .read_data(phys_in), .color(physics ? phys_out : color), .pixel(pixel),
                     .screen_x(screen_x), .screen_y(screen_y));

    // MMIO and drawing advance on the CPU store edge. BRAM writes half a
    // cycle later, so the last pixel is committed before BUSY drops.
    always @(negedge clk) begin
        if (reset) begin
            state <= IDLE;
            front <= 0;
            sky <= 0;
            atmosphere <= 0;
            {weather,moon,stars,motion,density,season} <= 0;
            body_x <= 0;
            body_y <= 0;
            pointer <= 0;
            cx <= 0;
            cy <= 0;
            world_on <= 0;
            text_on <= 1;
            x0 <= 0;
            y0 <= 0;
            arg_x <= 0;
            arg_y <= 0;
        end else case (state)
            IDLE: if (we) case (regno)
                0: begin
                    x <= x0;
                    y <= y0;
                    color <= data[15:8];
                    ch <= data[23:16];
                    zoom <= data[25:24];
                    case (data[7:0])
                        FILL: if (x0 < 320 && y0 < 240 && arg_x != 0 && arg_y != 0)
                            state <= FILL;
                        LINE: begin
                            err <= dx - dy;
                            state <= LINE;
                        end
                        GLYPH: if (x0 < 320 && y0 < 240) state <= GLYPH;
                        PRESENT: state <= PRESENT;
                        STEP: state <= STEP;
                        POINTER: begin cx <= x0[8:0]; cy <= y0[8:0]; end
                        ENVIRONMENT: begin
                            atmosphere <= 1;
                            {weather,moon,stars,motion,density,season} <= data[27:8];
                            body_x <= arg_x[8:0];
                            body_y <= arg_y[8:0];
                        end
                    endcase
                end
                1: begin x0 <= data[9:0]; y0 <= data[25:16]; end
                2: begin arg_x <= data[9:0]; arg_y <= data[25:16]; end
                3: palette[data[23:16]] <= data[11:0];
            endcase
            FILL, GLYPH: begin
                if (x == 319 || u == width - 1'b1) begin
                    x <= x0;
                    if (y == 239 || v == height - 1'b1) state <= IDLE;
                    else y <= y + 1'b1;
                end else x <= x + 1'b1;
            end
            LINE: begin
                if (x == arg_x && y == arg_y) state <= IDLE;
                else begin
                    if (step_x) x <= x < arg_x ? x + 1'b1 : x - 1'b1;
                    if (step_y) y <= y < arg_y ? y + 1'b1 : y - 1'b1;
                    err <= err - (step_x ? dy : 13'sd0) + (step_y ? dx : 13'sd0);
                end
            end
            STEP: if (phys_done) state <= IDLE;
            PRESENT: if (frame_start) begin
                // For PRESENT the color byte carries the layer enables.
                world_on <= color[0];
                text_on <= color[1];
                sky <= color[2];
                if (!color[2]) begin
                    atmosphere <= 0;
                    season <= 0;
                end
                pointer <= color[3];
                if (color[0]) front <= !front;
                state <= IDLE;
            end
            default: state <= IDLE;
        endcase
    end
endmodule
