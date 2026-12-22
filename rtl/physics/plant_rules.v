// Screen coordinates, before the gravity rotation. A biological event owns
// its 2x2 block for one tick so a moving particle cannot claim the same cell.
module plant_rules(
    input [31:0] block_in,
    input [7:0] variation,
    input grow,
    output reg changed,
    output reg [31:0] block_out
);
    localparam AIR = 0, SAND = 1, WATER = 2, SEED = 4, STEM = 5;
    wire [7:0] a, b, c, d;
    assign {a,b,c,d} = block_in;
    wire [3:0] ta = a[7:4], tb = b[7:4], tc = c[7:4], td = d[7:4];
    wire [7:0] bud = {5'b01011, variation[2:0]}; // 8..15 growth events
    wire left_tip = tc == STEM && c[3:0] != 0 && (ta == AIR || ta == WATER);
    wire right_tip = td == STEM && d[3:0] != 0 && (tb == AIR || tb == WATER);
    wire [7:0] tip = left_tip ? c : d;
    wire last = tip == 8'h51;
    wire bloom = last && variation[5];
    wire [7:0] next_tip = last ? (bloom ? 8'h70 : 8'h61) : tip - 1'b1;
    wire [7:0] side = left_tip ? b : a;
    wire free_side = side[7:4] == AIR;
    wire bend = free_side && !last && variation[2:0] == 0;
    wire [7:0] foliage = bloom ? 8'h71 : {7'b0110000, variation[4]};
    wire [7:0] branch = free_side && (bloom || variation[3:2] == 1) ? foliage : side;

    always @* begin
        changed = 1;
        // One adjacent drop is absorbed at germination. Dry seeds stay loose.
        if (ta == SEED && tb == WATER && tc == SAND)
            block_out = {bud,8'h00,c,d};
        else if (tb == SEED && ta == WATER && td == SAND)
            block_out = {8'h00,bud,c,d};
        else if (grow && left_tip)
            block_out = {bend ? 8'h50 : next_tip, bend ? next_tip : branch, 8'h50,d};
        else if (grow && right_tip)
            block_out = {bend ? next_tip : branch, bend ? 8'h50 : next_tip,c,8'h50};
        else begin
            changed = 0;
            block_out = block_in;
        end
    end
endmodule
