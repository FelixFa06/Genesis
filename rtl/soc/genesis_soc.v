module genesis_soc(
    input clk, reset,
    input acl_miso,
    input [16:0] pins,
    output [2:0] light,
    output audio_enable, audio_high,
    output acl_cs_n, acl_sclk, acl_mosi,
    input [7:0] ascii,
    input key_press, frame_start,
    input [9:0] x, y,
    output [11:0] rgb
);
    wire [31:0] pc, instruction, addr, wdata, rdata, ram_data, rom_data;
    wire iclk, rclk, wclk, we;
    wire [2:0] op;

    rv32ip cpu(
        .clock(clk), .reset(reset), .en(1'b1),
        .imemaddr(pc), .imemdataout(instruction), .imemclk(iclk),
        .dmemaddr(addr), .dmemdataout(rdata), .dmemdatain(wdata),
        .dmemrdclk(rclk), .dmemwrclk(wclk), .dmemop(op),
        .dmemwe(we), .dbgdata()
    );
    imem rom(.rdclk(iclk), .addr(pc), .dataout(instruction),
             .data_addr(addr), .memop(op), .load_data(rom_data));

    wire ram_sel = (addr[31:17] == 15'h4000);
    wire rom_sel = (addr[31:16] == 0);
    wire key_sel = (addr == 32'h1000_0000);
    wire time_sel = (addr == 32'h1000_0004);
    wire accel_sel = (addr == 32'h1000_0010);
    wire panel_sel = (addr == 32'h1000_0014);
    wire gpu_sel = addr[31:4] == 28'h3000000 && addr[1:0] == 0;
    wire text_sel = (addr[31:12] == 20'h20000 && addr[11:0] < 2240);
    wire sw = we && op == 3'b010;
    dmem ram(.addr(addr), .dataout(ram_data), .datain(wdata),
             .rdclk(rclk), .wrclk(wclk), .memop(op), .we(we && ram_sel));

    wire [8:0] key;
    wire [31:0] accel_sample;
    adxl362 accel(.clk(clk), .reset(reset), .miso(acl_miso), .cs_n(acl_cs_n),
                  .sclk(acl_sclk), .mosi(acl_mosi), .sample(accel_sample));

    key_fifo keyboard(.clk(wclk), .reset(reset), .push(key_press),
                      .ascii(ascii), .pop(sw && key_sel), .head(key));

    reg [14:0] sub_ms;
    reg [31:0] uptime;
    reg [4:0] row_base;
    reg title_visible;
    reg [11:0] cursor;
    always @(posedge wclk) begin
        if (reset) begin
            sub_ms <= 0;
            uptime <= 0;
            row_base <= 0;
            title_visible <= 0;
            cursor <= 12'hfff;
        end else begin
            if (sub_ms == 24999) begin
                sub_ms <= 0;
                uptime <= uptime + 1'b1;
            end else sub_ms <= sub_ms + 1'b1;
            if (sw && addr == 32'h1000_0008) begin
                row_base <= wdata[4:0];
                title_visible <= wdata[5];
            end
            if (sw && addr == 32'h1000_000c) cursor <= wdata[11:0];
        end
    end
    wire busy, covered, world_on, text_on;
    wire sprout;
    wire [16:0] controls;
    panel board(.clk(clk), .reset(reset), .pins(pins), .controls(controls),
                .write(sw && panel_sel), .command(wdata[9:0]), .sprout(sprout),
                .rgb(light), .audio_enable(audio_enable), .audio_high(audio_high));
    wire [11:0] text_rgb, world_rgb;
    assign rdata = key_sel ? {23'b0, key} : time_sel ? uptime :
                   accel_sel ? accel_sample :
                   panel_sel ? {15'b0,controls} :
                   gpu_sel && addr[3:2] == 0 ? {31'b0, busy} :
                   ram_sel ? ram_data : rom_sel ? rom_data : 32'b0;

    text_layer text_out(.clk(wclk), .we(we && text_sel && op == 3'b000),
                        .waddr(addr[11:0]), .wdata(wdata[7:0]),
                        .row_base(row_base), .title_visible(title_visible),
                        .cursor(cursor), .blink(!uptime[9]),
                        .x(x), .y(y), .covered(covered), .rgb(text_rgb));
    gpu graphics(.clk(clk), .reset(reset), .we(sw && gpu_sel),
                 .sprout(sprout),
                 .regno(addr[3:2]), .data(wdata), .busy(busy),
                 .frame_start(frame_start), .screen_x(x), .screen_y(y),
                 .world_on(world_on), .text_on(text_on), .rgb(world_rgb));
    assign rgb = text_on && covered ? text_rgb : world_on ? world_rgb : 12'h123;
endmodule
