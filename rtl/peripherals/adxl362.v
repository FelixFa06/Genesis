// ADXL362, SPI mode 0. Only the external pin toggles at 1.25 MHz.
// TICKS_PER_MS scales the long waits in simulation, never the serial clock.
module adxl362 #(parameter TICKS_PER_MS = 2500) (
    input clk, reset, miso,
    output reg cs_n, sclk,
    output mosi,
    output reg [31:0] sample
);
    localparam SOFT_RESET = 0, IDENTIFY = 1, FILTER = 2, MEASURE = 3,
               STATUS = 4, XYZ = 5;
    reg [2:0] command;
    reg [3:0] divider;
    reg [20:0] delay_ticks;
    reg [4:0] misses;
    reg [5:0] bits_left;
    reg [23:0] tx, rx;
    assign mosi = tx[23];

    (* ASYNC_REG = "TRUE" *) reg [1:0] miso_sync;
    always @(posedge clk) miso_sync <= {miso_sync[0], miso};

    wire bad_id = command == IDENTIFY && rx != 24'had1df2;
    wire bad_status = command == STATUS && (rx[7] || (!rx[0] && misses == 19));

    always @(posedge clk) begin
        if (reset) begin
            divider <= 0;
            cs_n <= 1;
            sclk <= 0;
            tx <= 0;
            command <= SOFT_RESET;
            delay_ticks <= 10 * TICKS_PER_MS;
            misses <= 0;
            sample <= 0;
        end else if (divider != 9) begin
            divider <= divider + 1'b1;
        end else begin
            divider <= 0;
            if (delay_ticks != 0) begin
                delay_ticks <= delay_ticks - 1'b1;
            end else if (cs_n) begin
                // One transaction per command. Reads send zeros after the address.
                cs_n <= 0;
                bits_left <= (command == IDENTIFY || command == XYZ) ? 40 : 24;
                case (command)
                    SOFT_RESET: tx <= 24'h0a1f52;
                    IDENTIFY:   tx <= 24'h0b0000;
                    FILTER:     tx <= 24'h0a2c13; // +/-2 g, 100 Hz, quarter bandwidth
                    MEASURE:    tx <= 24'h0a2d02;
                    STATUS:     tx <= 24'h0b0b00;
                    XYZ:        tx <= 24'h0b0800;
                endcase
            end else if (sclk) begin
                sclk <= 0;
                tx <= {tx[22:0], 1'b0};
                bits_left <= bits_left - 1'b1;
            end else if (bits_left != 0) begin
                sclk <= 1;
                rx <= {rx[22:0], miso_sync[1]};
            end else begin
                // Hold CS through the final falling edge and one more half period.
                cs_n <= 1;
                if (bad_id || bad_status) begin
                    sample[31:30] <= 2'b01; // Keep fault asserted until a complete sample.
                    command <= SOFT_RESET;
                    delay_ticks <= 500 * TICKS_PER_MS;
                    misses <= 0;
                end else case (command)
                    SOFT_RESET: begin
                        command <= IDENTIFY;
                        delay_ticks <= TICKS_PER_MS;
                    end
                    IDENTIFY: command <= FILTER;
                    FILTER: command <= MEASURE;
                    MEASURE: begin
                        command <= STATUS;
                        delay_ticks <= (50 + 5) * TICKS_PER_MS; // Settle, then first poll.
                    end
                    STATUS: if (rx[0]) command <= XYZ;
                            else begin
                                misses <= misses + 1'b1;
                                delay_ticks <= 5 * TICKS_PER_MS;
                            end
                    XYZ: begin
                        // Burst order is X, Y, Z. Pack X into the low byte for C.
                        sample <= {2'b10, sample[29:24] + 6'd1, rx[7:0], rx[15:8], rx[23:16]};
                        misses <= 0;
                        command <= STATUS;
                        delay_ticks <= 5 * TICKS_PER_MS;
                    end
                endcase
            end
        end
    end
endmodule
