// Capture only physical roots during STEP. Flip the list with the world.
// While VGA scans two copies of row n, prepare row n+1 in the other line RAM.
// 320 clear + 36*32 columns + pipeline < 1600 clocks, independent of overlap.
module plant_sprites(
    input clk, reset, front, flip, capture, sprout,
    input [8:0] wx, wy,
    input [7:0] material,
    input [1:0] season, density,
    input [5:0] motion,
    input [9:0] screen_x, screen_y,
    output room,
    output [4:0] ink
);
    localparam LIMIT = 36;
    reg [24:0] roots [0:127];
    reg [5:0] shown, pending, reserved;
    assign room = reserved < LIMIT;
    always @(negedge clk) begin
        if (reset || flip) begin
            shown <= reset ? 0 : pending;
            reserved <= reset ? 0 : pending;
            pending <= 0;
        end else begin
            if (sprout) reserved <= reserved + 1'b1;
            if (capture && material[7:4] >= 5 && material[7:4] <= 7 && pending < LIMIT) begin
                roots[{!front,pending}] <= {wx,wy[7:0],material};
                pending <= pending + 1'b1;
            end
        end
    end

    (* ram_style = "distributed" *) reg [4:0] lines [0:1023];
    // Fixed depth key per pixel so overlaps do not depend on capture order.
    (* ram_style = "distributed" *) reg [16:0] depth [0:1023];
    reg [10:0] cycle;
    reg [7:0] target;
    wire [10:0] offset = cycle - 11'd320;
    wire [5:0] index = offset[10:5];
    wire [8:0] rx;
    wire [7:0] ry, plant;
    assign {rx,ry,plant} = roots[{front,index}];
    // Register the sprite coordinates before evaluating the pixel art.
    reg [4:0] col;
    reg [7:0] height, kind;
    reg [8:0] dest;
    reg [1:0] hue;
    reg [5:0] signature;
    reg [16:0] key;
    reg valid;
    wire [4:0] paint;
    plant_pixel art(.col(col), .height(height), .kind(kind), .hue(hue),
        .signature(signature), .season(season), .density(density), .motion(motion), .ink(paint));
    always @(posedge clk) begin
        if (reset) begin
            cycle <= 1600;
            valid <= 0;
            target <= 0;
        end else if (screen_x == 1 && !screen_y[0] && screen_y >= 34 && screen_y < 442 && shown != 0) begin
            cycle <= 0;
            target <= screen_y[8:1] + 1'b1;
            valid <= 0;
        end else if (cycle < 1600) begin
            cycle <= cycle + 1'b1;
            valid <= cycle >= 320 && index < shown;
            if (cycle < 320) begin
                lines[{target[0],cycle[8:0]}] <= 0;
                depth[{target[0],cycle[8:0]}] <= 0;
            end else begin
                if (valid && dest < 320 && paint != 0 &&
                    key > depth[{target[0],dest}]) begin
                    lines[{target[0],dest}] <= paint;
                    depth[{target[0],dest}] <= key;
                end
                col <= offset[4:0];
                dest <= rx + offset[4:0] - 9'd16;
                height <= ry - target;
                kind <= plant;
                hue <= rx[1:0] ^ ry[2:1];
                signature <= rx[5:0] ^ {rx[8:6],rx[5:3]} ^ {ry[2:0],ry[5:3]};
                key <= {ry, rx};
            end
        end
    end
    assign ink = shown != 0 && screen_y >= 36 && screen_y < 444 ?
                 lines[{screen_y[1],screen_x[9:1]}] : 0;
endmodule

// Local column 16 is the stem. Height is measured upwards from the root.
// Indices 1..4 greens, 5..6 bark, 7..14 petal pairs, 15 pollen.
module plant_pixel(
    input [4:0] col,
    input [7:0] height, kind,
    input [1:0] hue,
    input [5:0] signature, motion,
    input [1:0] season, density,
    output reg [4:0] ink
);
    wire [3:0] age = kind[3:0];
    wire left = col < 16;
    wire [4:0] x = left ? 5'd16 - col : col - 5'd16;
    wire [5:0] h = height[5:0];
    wire [5:0] stalk = 3 + (age > 11 ? 22 : age * 2) + hue;
    // At maturity the canopy spans heights 37..61 above the root.
    wire [5:0] crown = 4 + age * 3;
    wire [5:0] dy = h < stalk ? stalk - h : h - stalk;
    wire [5:0] cy = h < crown ? crown - h : h - crown;
    wire evergreen = signature[1:0] == 0;
    wire [4:0] base = 2 + age[3:1] + age[3:2];
    wire [4:0] radius = season == 3 ? base - (base >> 2) :
                        season == 1 ? base + density[1] + (&density) : base;
    wire [5:0] blade = 2 + (age > 8 ? 8 : age) + hue[0];
    wire [3:0] petal = 7 + {hue,1'b0};
    // Three four-color ramps in the second sprite palette. Evergreen
    // foliage keeps the green ramp, even among the autumn trees.
    wire [1:0] autumn = signature[1:0] - 1'b1;
    wire [5:0] drift = motion + signature;
    wire [5:0] origin = kind[7:4] == 7 ? crown : stalk;
    wire [3:0] sway = drift[3] ? 7 - drift[2:0] : drift[2:0];
    wire [4:0] offset_x = (kind[7:4] == 7 ? 5'd8 : 5'd4) + (sway >> 1);
    wire shedding = (kind[7:4] == 7 && age >= 6 && !evergreen) ||
                    (kind[7:4] == 6 && age >= 13);
    wire falling = shedding && left == signature[3] && h + drift == {1'b0,origin} &&
                   (x == offset_x || (x == offset_x + 1 && h >= 6));
    // Mirror this quarter of the flower around the centre. The notches
    // reach the outline so the four petals read clearly on a VGA screen.
    wire lobe = (x <= 1 && dy <= 5) || (dy <= 1 && x <= 5) ||
                (x <= 2 && dy <= 4) || (dy <= 2 && x <= 4);
    // Two offset pairs of stepped, pointed leaves.
    wire [5:0] rise = h - (left ? 3 : 7);
    wire leaf = x >= 2 && x <= 7 && (rise < 6 || (rise >= 8 && rise < 14)) &&
                rise[2:0] >= (x >> 1) && rise[2:0] <= (x >> 1) + (x == 7 ? 0 : 2);
    always @* begin
        ink = 0;
        if (height < 64) case (kind[7:4])
            5: begin
                if (h <= blade && x <= 1) ink = left ? 4 : 2;
                if (h + 2 <= blade && x >= (h >> 1) && x <= (h >> 1) + 1)
                    ink = left ? 3 : 4;
                if (h + 4 <= blade && x == h + 1) ink = 2;
            end
            6: begin
                if (h <= stalk && (col == 16 || col == 15)) ink = left ? 3 : 1;
                if (leaf && h + 2 < stalk) ink = rise[2:0] == (x >> 1) ? 2 : 4;
                // A bud opens in three stages. Cut notches between petals.
                if (age >= 10 && x <= 2 && dy <= 2 && x + dy < 4)
                    ink = age < 12 ? 4 : petal;
                if (age >= 13 && x <= age - 10 && dy <= age - 10 && lobe)
                    ink = (h > stalk || (left && dy <= 1)) ? petal + 1'b1 : petal;
                if (age >= 13 && x <= 1 && dy <= 1) ink = 15;
            end
            7: begin
                if (h <= crown && x <= (age >= 8 ? 2 : 1)) ink = left ? 6 : 5;
                if (age >= 7 && h < crown && cy >= 5 && cy <= 12 &&
                    x + cy >= 12 && x + cy <= 13) ink = 6;
                // Clustered canopy with a shaded lower edge and sunlit flecks.
                if ((season != 3 || evergreen) && x <= 15 &&
                    x <= radius + (cy < 4 ? 2 : 0) && cy <= radius &&
                    x + cy <= radius + (radius >> 1) + (season == 1 && density != 0)) begin
                    ink = h < crown ? 1 : 2;
                    if (h >= crown && (left || x + cy < radius)) ink = 3;
                    if (h > crown && left && (col[2:1] ^ h[2:1]) == hue && cy > 2) ink = 4;
                    if (h < crown && cy < 6 && (col[2] ^ h[1])) ink = 2;
                    if (season == 2 && !evergreen) ink = {1'b1,autumn,2'b00} + ink - 1'b1;
                end
            end
        endcase
        if (season == 2 && height < 64 && h > 0 && ink == 0 && falling)
            ink = kind[7:4] == 7 ? {1'b1,autumn,2'b10} : petal + 1'b1;
    end
endmodule
