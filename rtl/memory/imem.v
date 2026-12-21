// Synchronous instruction ROM. The bootstrap fits in the Lab10 1 KiB ROM.
module imem(
    input rdclk,
    input [31:0] addr,
    output reg [31:0] dataout
);
    reg [31:0] ram [0:255];
    initial $readmemh("boot.hex", ram);
    always @(posedge rdclk)
        dataout <= ram[addr[9:2]];
endmodule
