module dmem(
	input  [31:0] addr,
	output [31:0] dataout,
	input  [31:0] datain,
	input  rdclk,
	input  wrclk,
	input [2:0] memop,
	input  we
);

	reg [31:0] raw;
	reg [1:0]  addr_lo;
	reg [2:0]  memop_r;

	always @(posedge rdclk) begin
		addr_lo <= addr[1:0];
		memop_r <= memop;
	end

	load_extend ext(.raw(raw), .low(addr_lo), .op(memop_r), .value(dataout));

    // 32K-deep byte banks give each byte its own write enable even when
    // Vivado maps a RAMB36 to a single bit at this depth.
    wire [3:0] lanes = memop[1:0] == 2'b00 ? (4'b0001 << addr[1:0]) :
                       memop[1:0] == 2'b01 ? (addr[1] ? 4'b1100 : 4'b0011) :
                       memop[1:0] == 2'b10 ? 4'b1111 : 4'b0000;
    wire [31:0] aligned = memop[1:0] == 2'b00 ? {4{datain[7:0]}} :
                          memop[1:0] == 2'b01 ? {2{datain[15:0]}} : datain;

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : bank
            (* ram_style = "block" *) reg [7:0] bytes [0:32767];
            always @(posedge rdclk)
                raw[8*i +: 8] <= bytes[addr[16:2]];
            always @(posedge wrclk)
                if (we && lanes[i])
                    bytes[addr[16:2]] <= aligned[8*i +: 8];
        end
    endgenerate
endmodule
