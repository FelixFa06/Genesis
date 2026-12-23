// One full pass over even-sized banks. Each block uses four reads, one
// rule cycle and four writes. The memory samples addresses on rising edges.
module physics_engine #(
    parameter WIDTH = 320, HEIGHT = 240, SOURCE_Y = 19
)(
    input clk, reset, run,
    input [1:0] gravity,
    input rain, sow, grow, storm, frozen, paint, room, winter,
    input [8:0] brush_x, brush_y,
    input [7:0] material,
    output [8:0] wx, wy,
    output sprout,
    input [7:0] read_data,
    output [16:0] addr,
    output write_en, done,
    output reg sweep,
    output [7:0] write_data
);
    reg [3:0] tick, phase;
    reg [7:0] thaw;
    reg [8:0] bx, by;
    reg [31:0] cells;
    reg [15:0] random_bits;
    reg has_water, previous_grow;

    // Padded coordinates 1..WIDTH, 1..HEIGHT. Stagger both axes, occasionally
    // changing their relative parity so particles can slide down either slope.
    wire start_x = !(phase[0] ^ phase[3]);
    wire start_y = !phase[0];
    wire last_x = bx >= WIDTH - 1;
    wire last_y = by >= HEIGHT - 1;
    wire [1:0] slot = tick < 4 ? tick[1:0] : tick[1:0] - 1'b1;
    wire [8:0] x = bx + slot[0], y = by + slot[1];
    assign wx = x - 1'b1;
    assign wy = y - 1'b1;
    wire valid = x > 0 && x <= WIDTH && y > 0 && y <= HEIGHT;
    // The second pass works entirely in the back bank, before PRESENT.
    wire [16:0] flow_addr;
    wire [7:0] flow_data;
    wire flow_write, flow_done;
    water_sweep #(.WIDTH(WIDTH), .HEIGHT(HEIGHT)) flow(
        .clk(clk), .run(sweep), .stagger(phase[0]), .gravity(gravity),
        .read_data(read_data), .addr(flow_addr), .write_en(flow_write),
        .write_data(flow_data), .done(flow_done));
    wire last_block = run && tick == 8 && last_x && last_y;
    assign addr = sweep ? flow_addr : valid ? (y - 1) * WIDTH + x - 1 : 0;
    assign write_en = sweep ? flow_write : run && tick >= 5 && valid;
    // One candidate per block on a single scan line. Only fill air left
    // after movement. The same LFSR selects the column and the density.
    wire source = !frozen && y == SOURCE_Y + 1 && slot[0] == random_bits[0] && cells[31:28] == 0;
    wire seed_here = source && sow && random_bits[3:1] == 0;
    wire drop_here = source && rain && (storm ? random_bits[3:1] == 1 : random_bits[5:1] == 1);
    // Brush covers a 9x9 square, or a single seed. Never touch the HUD.
    wire [8:0] dx = wx - brush_x + 9'd4, dy = wy - brush_y + 9'd4;
    wire hit = paint && wy >= 18 && wy < 222 &&
               (material[7:4] == 4 ? dx == 4 && dy == 4 : dx <= 8 && dy <= 8) &&
               (material == 0 || cells[31:28] == 0);
    // Spread neighboring flakes across 256 running passes. Newly melted
    // water participates in this frame's sweep.
    wire [7:0] patch_id = {wx[2:0], wx[7:3]} ^ {wy[0], wy[7:1]};
    wire melt = !winter && !frozen && cells[31:28] == 4'hb && patch_id == thaw;
    wire [7:0] particle = winter ? 8'hb0 : 8'h21;
    wire [7:0] outgoing = hit ? material : seed_here ? 8'h40 :
                          drop_here ? particle : melt ? 8'h20 : cells[31:24];
    assign write_data = sweep ? flow_data : outgoing;
    // Include the very last write, even when all preceding cells were dry.
    wire wet = has_water || (!frozen && valid && tick >= 5 && outgoing[7:4] == 2);
    assign done = sweep ? flow_done : last_block && !wet;

    wire [31:0] moved, planted;
    wire born;
    assign sprout = run && !sweep && !frozen && tick == 4 && born;
    material_rules rules(.block_in(cells), .gravity(gravity),
                         .spread(|random_bits[3:0]), .sink_seed(random_bits[6]), .block_out(moved));
    // Stretch each GROW pulse across both row alignments. Phase bit 1
    // lets trees wilt on every other support check on either alignment.
    plant_rules plants(.block_in(cells), .moved(moved), .variation(random_bits[15:8]),
                       .grow(grow || previous_grow), .tree_tick(phase[1]),
                       .room(room), .sprout(born), .block_out(planted));

    always @(negedge clk) begin
        if (reset) begin
            has_water <= 0;
            previous_grow <= 0;
            sweep <= 0;
            phase <= 0;
            thaw <= 0;
            tick <= 0;
            bx <= 1;
            by <= 1;
            random_bits <= 16'hace1;
        end else if (!run) begin
            has_water <= 0;
            sweep <= 0;
            bx <= start_x;
            by <= start_y;
            tick <= 0;
        end else if (sweep) begin
            if (flow_done) begin
                phase <= phase + 1'b1;
                sweep <= 0;
            end
        end else begin
            if (wet) has_water <= 1;
            if (last_block && !frozen) begin
                thaw <= thaw + 1'b1;
                previous_grow <= grow;
            end
            if (tick < 4)
                cells <= {cells[23:0], valid ? read_data : 8'h30};
            else if (tick == 4) begin
                if (!frozen) cells <= planted;
                if (!frozen) random_bits <= {random_bits[14:0], random_bits[15] ^ random_bits[13] ^
                                random_bits[12] ^ random_bits[10]};
            end else
                cells <= {cells[23:0], 8'b0};

            if (tick == 8) begin
                tick <= 0;
                bx <= last_x ? start_x : bx + 2;
                if (last_x) by <= by + 2;
                if (last_block && wet) sweep <= 1;
                if (done && !frozen) phase <= phase + 1'b1;
            end else tick <= tick + 1'b1;
        end
    end
endmodule
