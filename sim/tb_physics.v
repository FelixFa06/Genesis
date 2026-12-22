`timescale 1ns/1ps
module tb_physics;
    reg [31:0] block_in;
    wire [31:0] block_out;
    reg [1:0] gravity;
    reg spread;
    material_rules rules(.block_in(block_in), .block_out(block_out),
                         .gravity(gravity), .spread(spread), .sink_seed(1'b1));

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
    reg rain = 0, sow = 0, grow = 0;
    wire [31:0] planted;
    wire changed;
    reg [7:0] variation;
    reg room = 1;
    plant_rules plants(.block_in(block_in), .variation(variation), .grow(grow), .room(room),
                       .changed(changed), .block_out(planted));
    task life(input [31:0] start, expected, input active);
        begin
            block_in = start;
            #1;
            if (changed !== active || planted !== expected)
                $fatal(1, "plant %h -> %h, expected %h", start, planted, expected);
        end
    endtask
    physics_engine #(.WIDTH(W), .HEIGHT(H), .SOURCE_Y(1)) engine(
        .clk(clk), .reset(reset), .run(run), .gravity(gravity),
        .rain(rain), .sow(sow), .grow(grow),
        .storm(1'b0), .paint(1'b0), .frozen(1'b0), .room(1'b1),
        .brush_x(9'd0), .brush_y(9'd0), .material(8'd0),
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
    reg [31:0] noise;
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
        example('h40202130, 'h21204030, 0);
        example('h40503000, 'h40503000, 0);
        variation = 8'h05;
        life('h40001010, 'h40001010, 0); // dry
        life('h40200010, 'h40200010, 0); // unsupported
        room = 0;
        life('h40201010, 'h40201010, 0);
        room = 1;
        life('h40201010, 'h60001010, 1);
        life('h21433012, 'h00703012, 1);
        life('h41201010, 'h50001010, 1);
        life('h42201010, 'h60001010, 1);
        life('h00005d10, 'h00005d10, 0);
        grow = 1;
        life('h5e607e10, 'h5f617f10, 1);
        life('h5f6f7f10, 'h5f6f7f10, 0);
        grow = 0;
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

        // Use an explicit PRNG so CI runs do not depend on simulator $urandom.
        noise = 32'h9e3779b9;
        for (i = 0; i < N; i = i + 1) begin
            noise = noise ^ (noise << 13);
            noise = noise ^ (noise >> 17);
            noise = noise ^ (noise << 5);
            src[i] = noise[5:0];
        end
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
        // Run real STEP passes from a dry seed bed through rain and maturity.
        gravity = 0;
        for (i = 0; i < N; i = i + 1) src[i] = i >= N-W ? 8'h10 : 0;
        for (i = 0; i < 4; i = i + 1) src[W+i] = 8'h30;
        for (step = 0; step < 400; step = step + 1) begin
            sow = step < 8;
            rain = step >= 40 && step < 160;
            grow = step % 9 == 0;
            advance();
            for (i = 0; i < 8; i = i + 1) count[i] = 0;
            for (i = 0; i < N; i = i + 1) begin
                if (src[i][7:4] == 3 && dst[i] !== src[i]) $fatal(1, "source hit rock");
                if (src[i][7:4] >= 5 && dst[i][7:4] !== src[i][7:4])
                    $fatal(1, "uprooted plant");
                count[dst[i][7:4]] = count[dst[i][7:4]] + 1;
                src[i] = dst[i];
            end
            if (count[1] != W) $fatal(1, "garden lost sand");
            if (step == 39 && (count[4] == 0 || count[5]+count[6]+count[7] != 0 || count[2] != 0))
                $fatal(1, "dry bed");
            if (step == 159 && count[2] == 0) $fatal(1, "missing rain");
        end
        copies = 0;
        for (i = 0; i < N; i = i + 1)
            if (src[i][7:4] >= 5 && src[i][3:0] == 15) copies = copies + 1;
        if (copies == 0) $fatal(1, "no mature plants");
        $display("PASS dry seeds, rain, germination, growth and fixed vegetation");
        $display("GENESIS PASS");
        $finish;
    end
endmodule
