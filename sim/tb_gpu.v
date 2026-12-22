`timescale 1ns/1ps
module tb_gpu;
    reg clk = 0, reset = 1, we = 0, frame_start = 0;
    reg [1:0] regno;
    reg [31:0] data;
    reg [9:0] x = 0, y = 0;
    wire busy, world_on, text_on;
    wire [11:0] rgb;
    gpu dut(.clk(clk), .reset(reset), .we(we), .regno(regno), .data(data),
            .busy(busy), .frame_start(frame_start), .screen_x(x), .screen_y(y),
            .world_on(world_on), .text_on(text_on), .rgb(rgb));
    always #20 clk = !clk;

    task store(input [1:0] r, input [31:0] value);
        begin
            @(posedge clk); we = 1; regno = r; data = value;
            @(posedge clk); we = 0;
        end
    endtask

    task draw(input [31:0] pos, arg, cmd);
        begin
            store(1, pos); store(2, arg); store(0, cmd);
            wait (!busy);
        end
    endtask

    integer writes = 0;
    always @(posedge clk) if (dut.draw) begin
        writes = writes + 1;
        if (dut.write_addr >= 76800) $fatal(1, "address overflow");
    end

    initial begin
        #5000000;
        $fatal(1, "GPU timeout");
    end

    initial begin
        repeat (2) @(posedge clk);
        reset = 0;
        store(3, 32'h0001_0123);
        store(3, 32'h0002_0fed);
        draw(0, {16'd240,16'd320}, 'h101);
        if (writes != 76800) $fatal(1, "clear size");
        draw(0, {16'd2,16'd0}, 'h201);
        draw(320, {16'd2,16'd1}, 'h201);
        draw({16'd239,16'd318}, {16'd9,16'd6}, 'h201);
        if (writes != 76802 || dut.mem.b[76797] !== 1 ||
            dut.mem.b[76798] !== 2 || dut.mem.b[76799] !== 2)
            $fatal(1, "rectangle clipping");

        // Reverse, steep, horizontal, single point and offscreen lines.
        draw({16'd2,16'd5}, 1, 'h202);
        draw({16'd4,16'd9}, 11, 'h202);
        draw(320, 317, 'h202);
        draw(17, 17, 'h202);
        if (writes != 76816 || dut.mem.b[1] !== 2 || dut.mem.b[325] !== 1 ||
            dut.mem.b[323] !== 2 || dut.mem.b[645] !== 2 ||
            dut.mem.b[650] !== 2 || dut.mem.b[11] !== 2 ||
            dut.mem.b[17] !== 2 || dut.mem.b[319] !== 2 || dut.mem.b[320] !== 1)
            $fatal(1, "line coverage");
        draw(20, 0, 32'h0047_0203); // 1x G
        if (dut.mem.b[20] !== 1 || dut.mem.b[663] !== 2)
            $fatal(1, "transparent glyph");

        store(0, 'h104);
        store(0, 'h101);
        if (!busy || world_on || dut.front) $fatal(1, "early swap");
        frame_start = 1;
        @(posedge clk); #1; frame_start = 0;
        if (busy || !world_on || text_on || !dut.front) $fatal(1, "missed swap");
        // Inputs are the PREVIOUS VGA coordinate at the RAM read edge.
        x = 0; @(posedge clk); #1; if (rgb !== 12'h123) $fatal(1, "column 1");
        x = 1; @(posedge clk); #1; if (rgb !== 12'hfed) $fatal(1, "column 2");
        x = 2; @(posedge clk); #1; if (rgb !== 12'hfed) $fatal(1, "column 3");
        draw(1, {16'd1,16'd1}, 'h101);
        if (dut.mem.a[1] !== 1 || rgb !== 12'hfed) $fatal(1, "front corrupted");
        // 4x G has ink on glyph row 2 columns 3..6, each covering 4x4 cells.
        draw(0, {16'd16,16'd36}, 32'h0000_0a01);
        draw(0, 0, 32'h0247_2a03);
        if (dut.mem.a[8*320 + 12] !== 8'h2a ||
            dut.mem.a[11*320 + 27] !== 8'h2a ||
            dut.mem.a[7*320 + 12] === 8'h2a ||
            dut.mem.a[8*320 + 11] === 8'h2a ||
            dut.mem.a[11*320 + 28] === 8'h2a)
            $fatal(1, "4x glyph scaling");
        $display("PASS GPU clipping, lines, mask, palette, scaling and flip");
        $display("GENESIS PASS");
        $finish;
    end
endmodule
