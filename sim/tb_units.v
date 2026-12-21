`timescale 1ns/1ps
module tb_units;
    reg clk = 0, reset = 1;
    always #20 clk = ~clk;
    reg ps2_clk = 1, ps2_data = 1;
    `include "ps2_tasks.vh"

    wire [7:0] ascii;
    wire pressed, shift, caps;
    keyboard keys(.clk(clk), .clrn(!reset), .ps2_clk(ps2_clk), .ps2_data(ps2_data),
                  .shift(shift), .ctrl(), .alt(), .caps(caps),
                  .ascii_key(ascii), .key_press(pressed));

    reg pop = 0;
    wire [8:0] head;
    key_fifo queue(.clk(~clk), .reset(reset), .push(pressed), .ascii(ascii),
                   .pop(pop), .head(head));

    task consume(input [7:0] expected);
        begin
            if (head !== {1'b1, expected})
                $fatal(1, "key: expected %h, got %h", expected, head);
            @(posedge clk); pop = 1;
            @(posedge clk); pop = 0;
        end
    endtask

    reg [31:0] address, value;
    reg [2:0] operation;
    reg write = 0;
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

        $display("PASS byte lanes and signed/unsigned loads");
        reset = 0;
        frame(8'h1c, 1);
        send(8'h12); send(8'h59); send(8'hf0); send(8'h12);
        send(8'he0); send(8'hf0); send(8'h59);
        if (shift !== 1) $fatal(1, "right Shift lost");
        send(8'h1c); consume("A");
        send(8'hf0); send(8'h59);
        send(8'h58); send(8'h58); send(8'hf0); send(8'h58);
        if (caps !== 1 || shift !== 0) $fatal(1, "modifier state");
        send(8'h1c); consume("A");
        send(8'h12); send(8'h1c); consume("a");
        send(8'h16); consume("!");
        send(8'hf0); send(8'h12);
        send(8'h58); send(8'hf0); send(8'h58);
        if (head !== 0) $fatal(1, "unexpected key");
        $display("PASS parity, extended releases, both Shifts and Caps Lock");

        half_bit_ns = 40000;
        send(8'h5a); consume(8'h0d);
        send(8'hf0); send(8'h5a);
        send(8'h66); consume(8'h08);
        send(8'hf0); send(8'h66);
        half_bit_ns = 160;
        send(8'he0); send(8'h5a); consume(8'h0d);
        send(8'he0); send(8'hf0); send(8'h5a);
        if (head !== 0) $fatal(1, "key release generated input");

        // A corrupt break or interrupted extended sequence must not
        // swallow the first real key after the line returns to idle.
        send(8'hf0); frame(8'h1c, 1);
        send(8'h5a); consume(8'h0d);
        send(8'he0); tx_bit(0); tx_bit(1);
        repeat (33000) @(posedge clk);
        tx_bit(1);
        send(8'h66); consume(8'h08);
        if (head !== 0) $fatal(1, "unexpected input after partial frame");
        $display("PASS 12.5 kHz Enter/Backspace, keypad Enter and frame recovery");

        repeat (32) send(8'h1c);
        send(8'h32);
        consume("a");
        send(8'h21);
        repeat (31) consume("a");
        consume("c");
        if (head !== 0) $fatal(1, "FIFO did not drain");
        $display("PASS FIFO overflow, order and wrap");
        $display("GENESIS PASS");
        $finish;
    end
endmodule
