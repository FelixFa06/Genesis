`timescale 1ns/1ps
module tb_physics;
    reg [31:0] block_in;
    wire [31:0] block_out;
    reg [1:0] gravity;
    reg spread;
    material_rules rules(.block_in(block_in), .block_out(block_out),
                         .gravity(gravity), .spread(spread));

    task example(input [31:0] start, expected, input [1:0] direction);
        begin
            block_in = start;
            gravity = direction;
            spread = 1;
            #1;
            if (block_out !== expected)
                $fatal(1, "gravity %d: %h -> %h, expected %h", gravity, start, block_out, expected);
        end
    endtask

    // Small synchronous banks exercise all shifted edges and long runs cheaply.
    localparam W = 16, H = 12, N = W*H;
    reg clk = 0, reset = 1, run = 0;
    always #5 clk = !clk;
    reg [7:0] src [0:N-1], dst [0:N-1];
    reg [N-1:0] seen, swept;
    reg [7:0] read_data;
    wire [16:0] addr;
    wire [7:0] write_data;
    wire write_en, done, sweep;
    physics_engine #(.WIDTH(W), .HEIGHT(H)) engine(
        .clk(clk), .reset(reset), .run(run), .gravity(gravity),
        .read_data(read_data), .addr(addr), .write_en(write_en),
        .write_data(write_data), .done(done), .sweep(sweep));
    always @(posedge clk) if (run) begin
        if (addr >= N) $fatal(1, "address overflow");
        read_data <= sweep ? dst[addr] : src[addr];
        if (write_en) begin
            if (sweep) begin
                if (!(&seen) || swept[addr]) $fatal(1, "early or duplicate sweep write");
                swept[addr] = 1;
            end else begin
                if (seen[addr]) $fatal(1, "duplicate write");
                seen[addr] = 1;
            end
            dst[addr] = write_data;
        end
    end

    integer i, j, k, copies, step;
    integer count [0:255];
    task advance;
        begin
            seen = 0;
            swept = 0;
            @(negedge clk); #1; run = 1;
            wait (done);
            @(negedge clk); #1; run = 0;
            if (!(&seen)) $fatal(1, "incomplete block pass");
        end
    endtask

    initial begin
        #20000000;
        $fatal(1, "physics timeout");
    end
    initial begin
        // Distinct tags in the low nibble expose duplication even for equal types.
        for (i = 0; i < 2048; i = i + 1) begin
            gravity = i[9:8];
            spread = i[10];
            for (j = 0; j < 4; j = j + 1)
                block_in[8*j +: 8] = {2'b00, i[2*j +: 2], j[3:0]};
            #1;
            for (j = 0; j < 4; j = j + 1) begin
                copies = 0;
                for (k = 0; k < 4; k = k + 1)
                    if (block_in[8*j +: 8] === block_out[8*k +: 8]) copies = copies + 1;
                if (copies != 1) $fatal(1, "not a permutation: %h -> %h", block_in, block_out);
                if (block_in[8*j+4 +: 4] == 3 && block_in[8*j +: 8] !== block_out[8*j +: 8])
                    $fatal(1, "moving rock");
            end
        end
        example('h11002200, 'h22001100, 0); // sand sinks
        example('h11003000, 'h00003011, 0); // slide
        example('h11303000, 'h11303000, 0); // sealed corner
        example('h22003030, 'h00223030, 0); // spread
        example('h00110000, 'h11000000, 1);
        example('h00001100, 'h11000000, 2);
        example('h11000000, 'h00110000, 3);
        $display("PASS 2048 local permutations, gravity, sinking and flow");

        @(posedge clk); #1; reset = 0;
        // A supported pool should spread beyond the immediate neighbour.
        // A wall or sand barrier must block the same long exchange.
        gravity = 0;
        for (i = 0; i < N; i = i + 1) src[i] = 0;
        for (i = 0; i < 4; i = i + 1) src[N-W+i] = 8'h21;
        advance();
        if (dst[N-W+8] !== 8'h21) $fatal(1, "pool did not spread");
        for (j = 1; j <= 3; j = j + 2) begin
            for (i = 0; i < H; i = i + 1) src[i*W+6] = j << 4;
            repeat (2) begin
                advance();
                for (i = 7; i < W; i = i + 1)
                    if (dst[N-W+i][7:4] == 2) $fatal(1, "water crossed a barrier");
            end
        end
        for (i = 0; i < N; i = i + 1) src[i] = 0;
        src[2] = 8'h11;
        advance();
        if (swept != 0) $fatal(1, "dry scene ran water pass");
        $display("PASS pool spreading, solid barriers and dry bypass");

        for (i = 0; i < N; i = i + 1) src[i] = $urandom & 8'h3f;
        for (step = 0; step < 1000; step = step + 1) begin
            gravity = (step / 23) % 4;
            advance();
            if (!(&swept)) $fatal(1, "incomplete sweep %d", step);
            for (i = 0; i < 256; i = i + 1) count[i] = 0;
            for (i = 0; i < N; i = i + 1) begin
                if (src[i][7:4] == 3 && dst[i] !== src[i]) $fatal(1, "rock moved at %d", i);
                count[src[i]] = count[src[i]] + 1;
                count[dst[i]] = count[dst[i]] - 1;
                src[i] = dst[i];
            end
            for (i = 0; i < 256; i = i + 1)
                if (count[i] != 0) $fatal(1, "step %d lost material %h", step, i);
        end
        $display("PASS 1000 steps: every cell written once per pass, all 256 counts conserved");
        $display("GENESIS PASS");
        $finish;
    end
endmodule
