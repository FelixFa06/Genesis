// Set-2 keyboard. The decoder consumes every valid frame immediately.
// Buffer ASCII only at the CPU boundary (key_fifo).
module keyboard(
    input clk, clrn, ps2_clk, ps2_data,
    output shift,
    output reg ctrl, alt, caps,
    output reg [7:0] ascii_key,
    output reg key_press
);
    wire [7:0] code;
    wire valid, frame_error;
    ps2_receiver receiver(.clk(clk), .clrn(clrn), .ps2_clk(ps2_clk),
                          .ps2_data(ps2_data), .code(code), .valid(valid),
                          .frame_error(frame_error));

    reg extended, released, left_shift, right_shift, caps_down;
    assign shift = left_shift | right_shift;

    reg [7:0] ascii_tab [0:255];
    reg [7:0] shift_tab [0:255];
    initial $readmemh("scancode.txt", ascii_tab);
    initial $readmemh("shift_ascii.txt", shift_tab);

    // Two synchronous lookups. Delay the make strobe alongside the glyph.
    reg [7:0] plain;
    reg make;
    wire letter = plain >= "a" && plain <= "z";
    wire shifted = shift ^ (letter && caps);
    always @(posedge clk) begin
        plain <= ascii_tab[code];
        ascii_key <= shifted ? shift_tab[plain] : plain;
        key_press <= clrn && make && plain != 0;
        make <= 0;
        if (!clrn) begin
            extended <= 0;
            released <= 0;
            left_shift <= 0;
            right_shift <= 0;
            ctrl <= 0;
            alt <= 0;
            caps <= 0;
            caps_down <= 0;
        end else if (frame_error) begin
            // Never apply a broken key's E0/F0 prefix to the next key.
            extended <= 0;
            released <= 0;
        end else if (valid) begin
            case (code)
                8'he0: extended <= 1;
                8'hf0: released <= 1;
                default: begin
                    // Keypad Enter (E0 5A) shares the main Enter mapping.
                    // Ignore other extended codes, including fake Shift.
                    if (extended) begin
                        make <= !released && code == 8'h5a;
                    end else begin
                        case (code)
                            8'h12: left_shift <= !released;
                            8'h59: right_shift <= !released;
                            8'h14: ctrl <= !released;
                            8'h11: alt <= !released;
                            8'h58: begin
                                if (!released && !caps_down) caps <= !caps;
                                caps_down <= !released;
                            end
                            default: make <= !released;
                        endcase
                    end
                    released <= 0;
                    extended <= 0;
                end
            endcase
        end
    end
endmodule

module ps2_receiver(
    input clk, clrn, ps2_clk, ps2_data,
    output reg [7:0] code,
    output reg valid, frame_error
);
    (* ASYNC_REG = "TRUE" *) reg [2:0] clock_sync = 3'b111;
    (* ASYNC_REG = "TRUE" *) reg [1:0] data_sync = 2'b11;
    reg [9:0] frame;
    reg [3:0] count;
    reg [14:0] idle;
    wire good_frame = !frame[0] && (^frame[9:1]) && data_sync[1];
    always @(posedge clk) begin
        clock_sync <= {clock_sync[1:0], ps2_clk};
        data_sync <= {data_sync[0], ps2_data};
        valid <= 0;
        frame_error <= 0;
        if (!clrn) begin
            count <= 0;
            idle <= 0;
        end else if (clock_sync[2:1] == 2'b10) begin
            idle <= 0;
            if (count == 0 && data_sync[1]) begin
                // Ignore a falling edge while the data line is idle.
                frame_error <= 1;
            end else if (count == 10) begin
                // Start bit, eight data bits LSB first, odd parity, stop bit.
                valid <= good_frame;
                frame_error <= !good_frame;
                code <= frame[8:1];
                count <= 0;
            end else begin
                frame[count] <= data_sync[1];
                count <= count + 1'b1;
            end
        end else if (count != 0) begin
            // A reset or a lost edge can leave a partial frame. Allow
            // 32768 clocks (1.31 ms at 25 MHz) between falling edges.
            idle <= idle + 1'b1;
            if (&idle) begin
                count <= 0;
                frame_error <= 1;
            end
        end
    end
endmodule
