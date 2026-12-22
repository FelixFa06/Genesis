module top(
    input CLK100MHZ, CPU_RESETN, PS2_CLK, PS2_DATA,
    input ACL_MISO,
    input [11:0] SW,
    input BTNU, BTND, BTNL, BTNR, BTNC,
    output LED16_R, LED16_G, LED16_B, AUD_SD, AUD_PWM,
    output ACL_CSN, ACL_SCLK, ACL_MOSI,
    output [3:0] VGA_R, VGA_G, VGA_B, LED,
    output VGA_HS, VGA_VS
);
    // One 25 MHz clock domain for both CPU and video during bring-up.
    reg [1:0] divider = 0;
    always @(posedge CLK100MHZ) divider <= divider + 1'b1;
    wire clk = divider[1];

    (* ASYNC_REG = "TRUE" *) reg [2:0] reset_sync = 3'b111;
    always @(posedge clk) reset_sync <= {reset_sync[1:0], ~CPU_RESETN};
    wire reset = reset_sync[2];

    wire [7:0] ascii;
    wire key_press;
    keyboard keys(.clk(clk), .clrn(~reset), .ps2_clk(PS2_CLK), .ps2_data(PS2_DATA),
                  .shift(LED[0]), .ctrl(LED[1]), .alt(LED[2]), .caps(LED[3]),
                  .ascii_key(ascii), .key_press(key_press));

    wire [9:0] x, y;
    wire frame_start;
    wire [11:0] rgb;
    wire audio_high;
    // J8 has an external pull-up. Never drive A11 high.
    assign AUD_PWM = audio_high ? 1'bz : 1'b0;
    genesis_soc soc(.clk(clk), .reset(reset), .ascii(ascii), .key_press(key_press),
                    .pins({SW[11:8],BTNC,BTNR,BTNL,BTND,BTNU,SW[7:0]}),
                    .light({LED16_R,LED16_G,LED16_B}), .audio_enable(AUD_SD), .audio_high(audio_high),
                    .acl_miso(ACL_MISO), .acl_cs_n(ACL_CSN),
                    .acl_sclk(ACL_SCLK), .acl_mosi(ACL_MOSI),
                    .x(x), .y(y), .frame_start(frame_start), .rgb(rgb));
    vga_ctrl video(.clk(clk), .tick_25mhz(1'b1), .reset(reset), .vga_data(rgb),
                   .h_addr(x), .v_addr(y), .frame_start(frame_start),
                   .hsync(VGA_HS), .vsync(VGA_VS), .valid(),
                   .vga_r(VGA_R), .vga_g(VGA_G), .vga_b(VGA_B));
endmodule
