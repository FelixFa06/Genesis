// Root cells carry species and age. Larger shapes are drawn at scanout.
module plant_rules(
    input [31:0] block_in, moved,
    input [7:0] variation,
    input grow, tree_tick, room,
    output sprout,
    output [31:0] block_out
);
    wire [7:0] a, b, c, d;
    assign {a,b,c,d} = block_in;
    // A seed needs sand immediately below and a drop beside it.
    wire left = room && a[7:4] == 4 && b[7:4] == 2 && c[7:4] == 1;
    wire right = room && b[7:4] == 4 && a[7:4] == 2 && d[7:4] == 1;
    wire [1:0] kind = left ? a[1:0] : b[1:0];
    // Mixed seeds favour flowers, with occasional trees and grass.
    wire [7:0] mixed = variation[2:0] == 0 ? 8'h70 :
                       variation[2:1] == 1 ? 8'h50 : 8'h60;
    wire [7:0] bud = kind == 1 ? 8'h50 : kind == 2 ? 8'h60 :
                     kind == 3 ? 8'h70 : mixed;
    // Only the top row can see the cell directly below it. Each root
    // gets a turn every two running steps, independent of gravity.
    function [7:0] advance;
        input [7:0] p, below, motion;
        input grow_tick, wilt_tree;
        reg [3:0] age;
        begin
            age = p[3:0];
            advance = motion;
            if (p[7:4] >= 5 && p[7:4] <= 7) begin
                advance = p;
                if (below[7:4] == 1) begin
                    if (grow_tick && age != 15) advance = p + 1'b1;
                end else case (p[7:4])
                    5: advance = age < 2 ? 8'h41 : p - 8'd2;
                    6: advance = age == 0 ? 8'h42 : p - 1'b1;
                    7: if (wilt_tree) advance = age == 0 ? 8'h43 : p - 1'b1;
                endcase
            end
        end
    endfunction
    // Germination claims the block. Existing roots are solid in material_rules,
    // so changing their age in place still lets nearby sand move or refill a gap.
    assign sprout = left || right;
    wire [7:0] next_a = advance(a, c, moved[31:24], grow, tree_tick);
    wire [7:0] next_b = advance(b, d, moved[23:16], grow, tree_tick);
    assign block_out = left ? {bud,8'h00,c,d} : right ? {8'h00,bud,c,d} :
                       {next_a, next_b, moved[15:0]};
endmodule
