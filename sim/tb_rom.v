`timescale 1ns/1ps
module tb_rom;
    reg clk = 0;
    always #20 clk = ~clk;
    genesis_soc dut(.clk(clk), .reset(1'b1), .acl_miso(1'b0), .pins(17'b0),
                    .ascii(8'b0), .key_press(1'b0), .frame_start(1'b0),
                    .x(10'b0), .y(10'b0));

    // Probe both synchronous ports and the real SoC read mux without a CPU program.
    task probe(input [31:0] pc, address, input [2:0] op,
               input [31:0] instruction, value);
        begin
            @(negedge clk);
            force dut.pc = pc;
            force dut.addr = address;
            force dut.op = op;
            @(posedge clk); #1;
            if (dut.instruction !== instruction || dut.rdata !== value)
                $fatal(1, "fetch %h -> %h, load %h -> %h", pc, dut.instruction,
                       address, dut.rdata);
        end
    endtask

    initial begin
        probe('h0000, 'h3ffc, 2, 'h12345678, 'h10203040);
        probe('h3ffc, 'h4000, 2, 'h10203040, 'h55667788);
        probe('h4000, 'h8000, 2, 'h55667788, 'haabbccdd);
        probe('h8000, 'hc000, 2, 'haabbccdd, 'h2468ace0);
        probe('hc000, 'hfffc, 2, 'h2468ace0, 'h80fe7654);
        probe('hfffc, 'hfffe, 1, 'h80fe7654, 'hffff80fe);
        probe('h0000, 'hffff, 4, 'h12345678, 'h80);
        probe('hfffc, 'h10000, 2, 'h80fe7654, 0);
        $display("PASS 64 KiB dual-port ROM, byte lanes and unmapped boundary");
        $display("GENESIS PASS");
        $finish;
    end
endmodule
