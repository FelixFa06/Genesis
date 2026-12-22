// The two synchronous ROM ports serve instruction fetch and C constant loads.
module imem(
    input rdclk,
    input [31:0] addr, data_addr,
    input [2:0] memop,
    output reg [31:0] dataout,
    output [31:0] load_data
);
    (* rom_style = "block" *) reg [31:0] rom [0:16383];
    initial $readmemh("boot.hex", rom);

    reg [31:0] raw;
    reg [1:0] low;
    reg [2:0] operation;
    always @(posedge rdclk) begin
        dataout <= rom[addr[15:2]];
        raw <= rom[data_addr[15:2]];
        low <= data_addr[1:0];
        operation <= memop;
    end
    load_extend ext(.raw(raw), .low(low), .op(operation), .value(load_data));
endmodule
