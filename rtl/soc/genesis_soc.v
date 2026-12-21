module genesis_soc(
    input clk, reset,
    input [7:0] ascii,
    input key_press,
    input [9:0] x, y,
    output [11:0] rgb
);
    wire [31:0] pc, instruction, addr, wdata, rdata, ram_data;
    wire iclk, rclk, wclk, we;
    wire [2:0] op;

    rv32ip cpu(
        .clock(clk), .reset(reset), .en(1'b1),
        .imemaddr(pc), .imemdataout(instruction), .imemclk(iclk),
        .dmemaddr(addr), .dmemdataout(rdata), .dmemdatain(wdata),
        .dmemrdclk(rclk), .dmemwrclk(wclk), .dmemop(op),
        .dmemwe(we), .dbgdata()
    );
    imem rom(.rdclk(iclk), .addr(pc), .dataout(instruction));

    wire ram_sel = (addr[31:17] == 0);
    wire key_sel = (addr == 32'h1000_0000);
    wire text_sel = (addr[31:12] == 20'h20000 && addr[11:0] < 2100);
    dmem ram(.addr(addr), .dataout(ram_data), .datain(wdata),
             .rdclk(rclk), .wrclk(wclk), .memop(op), .we(we && ram_sel));

    // Peek on read, acknowledge by store. The core has no read strobe.
    // Prefer a new event over an acknowledgement in the same cycle.
    reg [8:0] key;
    always @(posedge wclk) begin
        if (reset) key <= 0;
        else if (key_press && ascii != 0) key <= {1'b1, ascii};
        else if (we && key_sel) key <= 0;
    end
    assign rdata = key_sel ? {23'b0, key} : ram_sel ? ram_data : 32'b0;

    text_layer text_out(.clk(wclk), .we(we && text_sel && op == 3'b000),
                        .waddr(addr[11:0]), .wdata(wdata[7:0]),
                        .x(x), .y(y), .rgb(rgb));
endmodule
