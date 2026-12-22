// Pin-level responder shared by the peripheral and firmware tests.
// Drive MISO after falling edges. The bench controls when samples are ready.
module adxl362_model #(parameter MS = 1000000) (
    input reset, cs_n, sclk, mosi,
    input good_id, config_error, ready,
    input [23:0] xyz,
    output reg miso
);
    reg [15:0] header;
    reg [23:0] reply;
    reg [7:0] data;
    reg [7:0] status;
    integer bits, stage = 0;
    time edge_time, earliest = 0;

    always @(posedge reset) begin
        stage = 0;
        earliest = 0;
    end

    always @(negedge cs_n) if (!reset) begin
        if (sclk !== 0 || $time < earliest) $fatal(1, "SPI early CS or wrong polarity");
        bits = 0;
        edge_time = $time;
    end

    always @(posedge sclk) if (!reset) begin
        if (cs_n !== 0 || $time - edge_time != 400) $fatal(1, "SPI rising edge");
        edge_time = $time;
        bits = bits + 1;
        if (bits <= 16) header = {header[14:0], mosi};
        else data = {data[6:0], mosi};
        if (bits == 16) case (header)
            16'h0b00: reply = good_id ? 24'had1df2 : 24'hffffff;
            16'h0b0b: begin
                status = {config_error, 6'b100000, ready};
                reply = {status, 16'b0};
            end
            16'h0b08: reply = xyz;
            default: reply = 0;
        endcase
    end

    always @(negedge sclk) if (!reset && !cs_n) begin
        if ($time - edge_time != 400) $fatal(1, "SPI falling edge");
        edge_time = $time;
        if (bits >= 16) begin
            miso <= #60 reply[23];
            reply = {reply[22:0], 1'b0};
        end
    end

    always @(posedge cs_n) if (!reset && bits > 0) begin
        if (sclk !== 0 || $time - edge_time < 400) $fatal(1, "SPI CS hold");
        earliest = $time + 400;
        case (stage)
            0: begin
                if (bits != 24 || {header,data} !== 24'h0a1f52) $fatal(1, "soft reset");
                earliest = $time + MS;
                stage = 1;
            end
            1: begin
                if (bits != 40 || header !== 16'h0b00) $fatal(1, "ID burst");
                stage = good_id ? 2 : 0;
                if (!good_id) earliest = $time + 500*MS;
            end
            2: begin
                if (bits != 24 || {header,data} !== 24'h0a2c13) $fatal(1, "filter");
                stage = 3;
            end
            3: begin
                if (bits != 24 || {header,data} !== 24'h0a2d02) $fatal(1, "measure");
                earliest = $time + 50*MS;
                stage = 4;
            end
            4: begin
                // A reset is allowed here after the data-ready timeout.
                if (bits == 24 && {header,data} === 24'h0a1f52) begin
                    earliest = $time + MS;
                    stage = 1;
                end else begin
                    if (bits != 24 || header !== 16'h0b0b) $fatal(1, "status");
                    if (status[7]) stage = 0;
                    else if (status[0]) stage = 5;
                    else earliest = $time + 5*MS;
                end
            end
            5: begin
                if (bits != 40 || header !== 16'h0b08) $fatal(1, "XYZ burst");
                earliest = $time + 5*MS;
                stage = 4;
            end
        endcase
        miso <= 1'bz;
    end
endmodule
