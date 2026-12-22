// In-place pass on the completed back bank. Walk 16-lane strips from the
// gravity-facing edge up. Keep one row until its upper neighbour arrives.
module water_sweep #(
    parameter WIDTH = 320, HEIGHT = 240
)(
    input clk, run, stagger,
    input [1:0] gravity,
    input [7:0] read_data,
    output [16:0] addr,
    output write_en, done,
    output [7:0] write_data
);
    reg [5:0] tick;
    reg [8:0] base, depth;
    reg [127:0] row, below;
    wire horizontal = gravity[0];
    wire [8:0] lanes = horizontal ? HEIGHT : WIDTH;
    wire [8:0] rows = horizontal ? WIDTH : HEIGHT;
    wire writing = tick >= 18;
    wire [8:0] lane = base + (writing ? tick - 6'd18 : tick) - 9'd8;
    wire [8:0] level = depth - writing;
    wire [8:0] along = gravity == 0 || gravity == 3 ? rows - 1'b1 - level : level;
    wire [8:0] x = horizontal ? along : lane;
    wire [8:0] y = horizontal ? lane : along;
    wire valid = lane < lanes && level < rows;
    assign addr = valid ? y * WIDTH + x : 0;
    assign write_en = run && writing && valid;
    assign write_data = row[7:0];
    assign done = run && tick == 33 && depth == rows && base + 16 >= lanes + 8;

    // Pair lanes eight apart. Only exchange water and air, with a clear
    // path between them. Isolated airborne drops fall instead of spraying.
    wire [15:0] air, water, open_path, supported;
    wire [127:0] spread, upper, lower;
    genvar i;
    generate
        for (i = 0; i < 16; i = i + 1) begin : lane_rules
            assign air[i] = row[8*i+4 +: 4] == 0;
            assign water[i] = row[8*i+4 +: 4] == 2;
            assign open_path[i] = air[i] || water[i];
            assign supported[i] = below[8*i+4 +: 4] != 0;
            wire drop = water[i] && !supported[i];
            assign upper[8*i +: 8] = drop ? below[8*i +: 8] : row[8*i +: 8];
            assign lower[8*i +: 8] = drop ? row[8*i +: 8] : below[8*i +: 8];
        end
        for (i = 0; i < 8; i = i + 1) begin : pairs
            wire right = water[i] && air[i+8] &&
                         (supported[i] || &water[i+1 +: 2]);
            wire left = air[i] && water[i+8] &&
                        (supported[i+8] || &water[i+6 +: 2]);
            wire swap = (&open_path[i+1 +: 7]) && (left || right);
            assign spread[8*i +: 8] = swap ? row[8*i+64 +: 8] : row[8*i +: 8];
            assign spread[8*i+64 +: 8] = swap ? row[8*i +: 8] : row[8*i+64 +: 8];
        end
    endgenerate

    // 16 reads, lateral exchange, drop, 16 writes one row behind.
    // Virtual rock rows prime and drain the strip without touching memory.
    always @(negedge clk) begin
        if (!run) begin
            tick <= 0;
            base <= stagger ? 0 : 8;
            depth <= 0;
            below <= {16{8'h30}};
        end else begin
            if (tick < 16)
                row <= {valid ? read_data : 8'h30, row[127:8]};
            else if (tick == 16)
                row <= spread;
            else if (tick == 17) begin
                // The lateral result is already in row.
                below <= upper;
                row <= lower;
            end else row <= {8'b0, row[127:8]};
            if (tick == 33) begin
                tick <= 0;
                if (depth == rows) begin
                    depth <= 0;
                    base <= base + 16;
                end else depth <= depth + 1'b1;
            end else tick <= tick + 1'b1;
        end
    end
endmodule
