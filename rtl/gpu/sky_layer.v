// Scanout only. Coordinates are world pixels. The CPU supplies the orbital
// position, so the raster path needs only small adders and comparisons.
module sky_layer(
    input [8:0] x, y, body_x, body_y,
    input [10:0] motion,
    input [1:0] stars, weather, season,
    input moon, enabled,
    output reg [7:0] ink
);
    wire [8:0] orbital_x = x + 9'd20;
    wire [8:0] dx = orbital_x < body_x ? body_x - orbital_x : orbital_x - body_x;
    wire [8:0] dy = y < body_y ? body_y - y : y - body_y;
    wire [9:0] diagonal = {1'b0,dx} + dy;
    wire disk = dx <= 8 && dy <= 8 && diagonal <= 11;
    wire halo = dx <= 13 && dy <= 13 && diagonal <= 18;
    // A fixed, uneven field. Promote a few stars to tiny crosses at night.
    wire [4:0] u = x[8:4];
    wire [3:0] v = y[7:4];
    wire [3:0] sx = (u[3:0] + {v[1:0],v[3:2]}) ^ {v[2:0],u[4]};
    wire [3:0] sy = (v + {u[1:0],u[3:2]}) ^ {u[2:0],v[3]};
    wire [1:0] rank = sx[2:1] ^ sy[1:0];
    wire [3:0] a = x[3:0] - sx, b = y[3:0] - sy;
    wire point = a == 0 && b == 0;
    wire sparkle = rank == 0 && stars == 3 && sx[3] &&
                   ((a == 0 && (b == 1 || b == 15)) ||
                    (b == 0 && (a == 1 || a == 15)));

    // Two banks of stepped cumulus, with a bright lip and flat shadow.
    // Wrapping subtraction lets each bank drift seamlessly across x=0.
    function [1:0] cloud;
        input [7:0] col, h;
        input tall;
        reg [4:0] roof;
        begin
            roof = 0;
            if (col < 78) roof = 2;
            if (col >= 7 && col < 67) roof = 5;
            if (col >= 14 && col < 28) roof = 8;
            if (col >= 23 && col < 55) roof = 10;
            if (col >= 28 && col < 49) roof = tall ? 17 : 12;
            if (col >= 35 && col < 45) roof = tall ? 21 : 13;
            if (col >= 56 && col < 63) roof = 7;
            if (col >= 85 && col < 101) roof = 1;
            cloud = h >= roof ? 0 : h < 3 ? 1 : 2;
        end
    endfunction
    wire tall = weather != 0 || season == 1;
    wire [1:0] far_cloud = cloud(x[7:0] - motion[10:3] - 8'd44, 8'd54 - y[7:0], tall);
    wire [1:0] near_cloud = cloud(x[7:0] - motion[9:2] - 8'd178, 8'd98 - y[7:0], tall);
    wire [1:0] low_cloud = cloud(x[7:0] - motion[9:2] - 8'd13, 8'd139 - y[7:0], weather == 2);
    wire [1:0] clouds = far_cloud | near_cloud | low_cloud;
    always @* begin
        ink = {4'h8,y[7:4]};
        if (enabled) begin
            if (weather == 0 && rank < stars && (point || sparkle))
                ink = rank == 0 ? 8'he1 : 8'he0;
            if (halo) ink = 8'he2;
            if (disk) ink = moon && orbital_x > body_x && dy < 5 ? 8'he2 : 8'he3;
            if (clouds != 0) ink = clouds == 1 ? 8'he4 : 8'he5;
        end
    end
endmodule
