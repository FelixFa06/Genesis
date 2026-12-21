// Accelerated PS/2 transmission, still allowing four SoC clocks per half bit.
task tx_bit(input value);
    begin
        ps2_data = value;
        #160 ps2_clk = 0;
        #160 ps2_clk = 1;
    end
endtask

task frame(input [7:0] code, input bad_parity);
    integer j;
    begin
        tx_bit(0);
        for (j = 0; j < 8; j = j + 1) tx_bit(code[j]);
        tx_bit((~^code) ^ bad_parity);
        tx_bit(1);
        #400;
    end
endtask

task send(input [7:0] code);
    frame(code, 0);
endtask
