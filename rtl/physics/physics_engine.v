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
    output [7:0] write_data
);
    reg [3:0] tick, phase;
    reg [8:0] bx, by;
    reg [31:0] cells;
    reg [15:0] random_bits;

    // Padded coordinates 1..WIDTH, 1..HEIGHT. Stagger both axes, occasionally
    // changing their relative parity so particles can slide down either slope.
    wire start_x = !(phase[0] ^ phase[3]);
    wire start_y = !phase[0];
    wire last_x = bx >= WIDTH - 1;
    wire last_y = by >= HEIGHT - 1;
    wire [1:0] slot = tick < 4 ? tick[1:0] : tick[1:0] - 1'b1;
    wire [8:0] x = bx + slot[0], y = by + slot[1];
    wire valid = x > 0 && x <= WIDTH && y > 0 && y <= HEIGHT;
    assign addr = valid ? (y - 1) * WIDTH + x - 1 : 0;
    assign write_en = run && tick >= 5 && valid;
    assign write_data = cells[31:24];
    assign done = run && tick == 8 && last_x && last_y;

    wire [31:0] next_cells;
    material_rules rules(.block_in(cells), .gravity(gravity),
                         .spread(|random_bits[3:0]), .block_out(next_cells));

    always @(negedge clk) begin
        if (reset) begin
            phase <= 0;
            tick <= 0;
            bx <= 1;
            by <= 1;
            random_bits <= 16'hace1;
        end else if (!run) begin
            bx <= start_x;
            by <= start_y;
            tick <= 0;
        end else begin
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
                if (done) phase <= phase + 1'b1;
            end else tick <= tick + 1'b1;
        end
    end
endmodule
