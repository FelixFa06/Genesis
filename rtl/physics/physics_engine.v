// One full pass over even-sized banks. Each block uses four reads, one
// permutation and four writes. The memory samples addresses on rising edges.
module physics_engine #(
    parameter WIDTH = 320, HEIGHT = 240
)(
    input clk, reset, run,
    input [1:0] gravity,
    input [7:0] read_data,
    output [16:0] addr,
    output write_en, done,
    output reg sweep,
    output [7:0] write_data
);
    reg [3:0] tick, phase;
    reg [8:0] bx, by;
    reg [31:0] cells;
    reg [15:0] random_bits;
    reg has_water;

    // Padded coordinates 1..WIDTH, 1..HEIGHT. Stagger both axes, occasionally
    // changing their relative parity so particles can slide down either slope.
    wire start_x = !(phase[0] ^ phase[3]);
    wire start_y = !phase[0];
    wire last_x = bx >= WIDTH - 1;
    wire last_y = by >= HEIGHT - 1;
    wire [1:0] slot = tick < 4 ? tick[1:0] : tick[1:0] - 1'b1;
    wire [8:0] x = bx + slot[0], y = by + slot[1];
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
    assign write_data = sweep ? flow_data : cells[31:24];
    assign done = sweep ? flow_done : last_block && !has_water;

    wire [31:0] next_cells;
    material_rules rules(.block_in(cells), .gravity(gravity),
                         .spread(|random_bits[3:0]), .block_out(next_cells));

    always @(negedge clk) begin
        if (reset) begin
            has_water <= 0;
            sweep <= 0;
            phase <= 0;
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
            if (tick < 4 && valid && read_data[7:4] == 2) has_water <= 1;
            if (tick < 4)
                cells <= {cells[23:0], valid ? read_data : 8'h30};
            else if (tick == 4) begin
                cells <= next_cells;
                random_bits <= {random_bits[14:0], random_bits[15] ^ random_bits[13] ^
                                random_bits[12] ^ random_bits[10]};
            end else
                cells <= {cells[23:0], 8'b0};

            if (tick == 8) begin
                tick <= 0;
                bx <= last_x ? start_x : bx + 2;
                if (last_x) by <= by + 2;
                if (last_block && has_water) sweep <= 1;
                if (done) phase <= phase + 1'b1;
            end else tick <= tick + 1'b1;
        end
    end
endmodule
