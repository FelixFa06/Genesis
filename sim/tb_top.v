`timescale 1ns/1ps
module tb_top;
    reg clk = 0, reset_n = 0;
    reg ps2_clk = 1, ps2_data = 1;
    wire [3:0] r, g, b, led;
    wire hs, vs;
    top dut(.CLK100MHZ(clk), .CPU_RESETN(reset_n),
            .PS2_CLK(ps2_clk), .PS2_DATA(ps2_data),
            .VGA_R(r), .VGA_G(g), .VGA_B(b), .VGA_HS(hs), .VGA_VS(vs), .LED(led));
    always #5 clk = ~clk;

    // Accelerated PS/2 transmission, still allowing ten SoC clocks per half bit.
    task tx_bit(input value);
        begin
            ps2_data = value;
            #400 ps2_clk = 0;
            #400 ps2_clk = 1;
        end
    endtask

    task send(input [7:0] code);
        integer j;
        begin
            tx_bit(0);
            for (j = 0; j < 8; j = j + 1) tx_bit(code[j]);
            tx_bit(~^code);
            tx_bit(1);
            #2000;
        end
    endtask

    task check_cell(input integer index, input [7:0] expected);
        begin
            if (dut.soc.text_out.cells.mem[index] !== expected) begin
                $display("FAIL cell %0d, expected %h, got %h", index, expected,
                         dut.soc.text_out.cells.mem[index]);
                $finish;
            end
        end
    endtask

    // Separate RAM instance: catch broken byte enables even if word I/O passes.
    reg [31:0] address, value;
    reg [2:0] operation;
    reg write = 0;
    reg ram_ok = 0;
    wire [31:0] data;
    dmem probe(.addr(address), .datain(value), .dataout(data), .memop(operation),
               .rdclk(clk), .wrclk(~clk), .we(write));

    task store(input [31:0] a, input [2:0] op, input [31:0] v);
        begin
            @(posedge clk); #1;
            address = a; operation = op; value = v; write = 1;
            @(negedge clk); #1 write = 0;
        end
    endtask

    task check_load(input [31:0] a, input [2:0] op, input [31:0] expected);
        begin
            address = a; operation = op;
            @(posedge clk); #1;
            if (data !== expected) begin
                $display("FAIL RAM addr=%h op=%b expected=%h got=%h", a, op, expected, data);
                $finish;
            end
        end
    endtask

    initial begin
        store(0, 2, 32'h12345678);
        store(1, 0, 32'hc1);
        store(2, 1, 32'hfedc);
        store(32'h1fffc, 2, 32'h55aaff00);
        check_load(0, 2, 32'hfedcc178);
        check_load(1, 0, 32'hffffffc1);
        check_load(1, 4, 32'hc1);
        check_load(2, 1, 32'hfffffedc);
        check_load(2, 5, 32'hfedc);
        check_load(32'h1fffc, 2, 32'h55aaff00);
        ram_ok = 1;
        $display("PASS byte lanes and signed/unsigned loads");
    end

    reg [95:0] greeting = "Hello World!";
    integer i;
    initial begin
        #500 reset_n = 1;
        repeat (12000) @(posedge dut.clk);
        for (i = 0; i < 12; i = i + 1)
            check_cell(i, greeting[95 - 8*i -: 8]);
        check_cell(2099, 0);
        $display("PASS boot, SRAM load-use, clear, greeting");

        send(8'h1c); send(8'hf0); send(8'h1c);
        send(8'h12); send(8'h32); send(8'hf0); send(8'h32);
        send(8'hf0); send(8'h12);
        check_cell(70, "a");
        check_cell(71, "B");
        check_cell(72, 0);
        if (led !== 0 || dut.soc.key !== 0) begin
            $display("FAIL modifier release or key acknowledgement");
            $finish;
        end
        $display("PASS PS/2, shift, MMIO echo");

        wait (dut.video.valid && dut.x == 1 && dut.y == 2);
        #1;
        if ({r,g,b} !== 12'hfd8 || {hs,vs} !== 2'b11) begin
            $display("FAIL first H pixel");
            $finish;
        end
        wait (dut.x == 2 && dut.y == 2 && dut.video.valid);
        wait (!dut.video.valid);
        #1;
        if ({r,g,b} !== 0) begin
            $display("FAIL blanking");
            $finish;
        end
        wait (ram_ok);
        $display("GENESIS PASS");
        $finish;
    end

    initial begin
        #2000000;
        $display("FAIL simulation timeout");
        $finish;
    end
endmodule
