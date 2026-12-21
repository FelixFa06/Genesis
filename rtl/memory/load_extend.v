// Both memories latch the byte offset and operation with their read data.
module load_extend(
    input [31:0] raw,
    input [1:0] low,
    input [2:0] op,
    output reg [31:0] value
);
    wire [7:0] octet = raw[8*low +: 8];
    wire [15:0] half = raw[16*low[1] +: 16];
    always @(*) begin
        case (op)
            3'b000: value = {{24{octet[7]}}, octet};
            3'b001: value = {{16{half[15]}}, half};
            3'b100: value = {24'b0, octet};
            3'b101: value = {16'b0, half};
            default: value = raw;
        endcase
    end
endmodule
