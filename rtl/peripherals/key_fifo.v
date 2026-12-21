// A read peeks. Only a store pops, since the core has no read strobe.
module key_fifo(
    input clk, reset,
    input push, pop,
    input [7:0] ascii,
    output [8:0] head
);
    reg [7:0] data [0:31];
    reg [5:0] rd, wr;
    wire empty = (wr == rd);
    wire full = (wr[4:0] == rd[4:0]) && (wr[5] != rd[5]);
    wire take = pop && !empty;
    assign head = empty ? 9'b0 : {1'b1, data[rd[4:0]]};
    always @(posedge clk) begin
        if (reset) begin
            rd <= 0;
            wr <= 0;
        end else begin
            if (take) rd <= rd + 1'b1;
            if (push && ascii != 0 && (!full || take)) begin
                data[wr[4:0]] <= ascii;
                wr <= wr + 1'b1;
            end
        end
    end
endmodule
