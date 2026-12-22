// Row-major 2x2 block. Rotate gravity to down, swap disjoint pairs, rotate back.
module material_rules(
    input [31:0] block_in,
    input [1:0] gravity,
    input spread, sink_seed,
    output [31:0] block_out
);
    localparam AIR = 0, SAND = 1, WATER = 2, ROCK = 3, SEED = 4, SNOW = 11;

    function [31:0] rotate;
        input [31:0] cells;
        input [1:0] turns;
        reg [7:0] a, b, c, d;
        begin
            {a,b,c,d} = cells;
            case (turns)
                0: rotate = {a,b,c,d};
                1: rotate = {b,d,a,c};
                2: rotate = {d,c,b,a};
                3: rotate = {c,a,d,b};
            endcase
        end
    endfunction

    function falls;
        input [3:0] top, bottom;
        input sink;
        begin
            falls = ((top == SAND || top == SNOW) && (bottom == AIR || bottom == WATER)) ||
                    (top == WATER && bottom == AIR) ||
                    (top == SEED && (bottom == AIR || (bottom == WATER && sink)));
        end
    endfunction

    wire [7:0] a, b, c, d;
    assign {a,b,c,d} = rotate(block_in, gravity);
    wire [3:0] ta = a[7:4], tb = b[7:4], tc = c[7:4], td = d[7:4];
    wire left_falls = falls(ta, tc, sink_seed);
    wire right_falls = falls(tb, td, sink_seed);
    // A rooted plant is as solid as rock. A loose seed can still move.
    function solid;
        input [3:0] t;
        solid = t == ROCK || (t > SEED && t != SNOW);
    endfunction
    wire sa = solid(ta), sb = solid(tb), sc = solid(tc), sd = solid(td);
    wire flow_top = spread && ((ta == WATER && tb == AIR) || (tb == WATER && ta == AIR));
    wire flow_bottom = spread && ((tc == WATER && td == AIR) || (td == WATER && tc == AIR));
    reg [31:0] result;
    always @* begin
        if (left_falls || right_falls)
            result = {left_falls ? c : a, right_falls ? d : b,
                      left_falls ? a : c, right_falls ? b : d};
        else if (falls(ta, td, sink_seed) && !(sb && sc))
            result = {d,b,c,a};
        else if (falls(tb, tc, sink_seed) && !(sa && sd))
            result = {a,c,b,d};
        else
            result = {flow_top ? {b,a} : {a,b}, flow_bottom ? {d,c} : {c,d}};
    end
    assign block_out = rotate(result, 2'd0 - gravity);
endmodule
