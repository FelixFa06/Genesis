// Root cells carry species and age. Larger shapes are drawn at scanout.
module plant_rules(
    input [31:0] block_in,
    input [7:0] variation,
    input grow, room,
    output sprout,
    output changed,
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
    function [7:0] advance;
        input [7:0] p;
        input tick;
        begin
            advance = (tick && p[7:4] >= 5 && p[7:4] <= 7 && p[3:0] != 15)
                      ? p + 1'b1 : p;
        end
    endfunction
    assign sprout = left || right;
    wire [31:0] older = {advance(a,grow),advance(b,grow),advance(c,grow),advance(d,grow)};
    assign changed = sprout || older != block_in;
    assign block_out = left ? {bud,8'h00,c,d} : right ? {8'h00,bud,c,d} : older;
endmodule
