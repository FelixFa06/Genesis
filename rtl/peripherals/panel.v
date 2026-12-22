// Board controls, low-duty RGB feedback and mono sound. One MMIO word.
module panel #(parameter MS = 25000)(
    input clk, reset,
    input [16:0] pins,
    input write, sprout,
    input [9:0] command,
    output reg [16:0] controls,
    output [2:0] rgb,
    output audio_enable, audio_high
);
    (* ASYNC_REG = "TRUE" *) reg [16:0] meta, sync;
    reg [16:0] first, second, third;
    reg [14:0] divider;
    wire sample = divider == MS - 1;
    always @(posedge clk) begin
        if (reset) begin
            meta <= 0; sync <= 0; controls <= 0;
            first <= 0; second <= 0; third <= 0; divider <= 0;
        end else begin
            meta <= pins;
            sync <= meta;
            divider <= sample ? 0 : divider + 1'b1;
            if (sample) begin
                first <= sync; second <= first; third <= second;
                controls <= (first & second & third & sync) |
                            (controls & (first | second | third | sync));
            end
        end
    end

    reg [6:0] status;
    reg winter;
    wire active = status[0], running = status[1];
    wire [1:0] weather = status[3:2];
    reg [7:0] carrier;
    reg [15:0] noise;
    reg [23:0] phase;
    reg [9:0] pitch;
    reg [7:0] envelope;
    reg signed [6:0] wind;
    wire signed [6:0] amplitude = {3'b000,envelope[7:4]};
    wire signed [6:0] note = phase[23] ? amplitude : -amplitude;
    // Softer, slower gusts in winter. Keep both intensity settings audible.
    wire signed [6:0] bed = !running || weather == 0 ? 7'sd0 :
                            weather == 2 ? wind : wind >>> 2;
    wire [7:0] duty = 8'd128 + {{1{note[6]}},note} + {{1{bed[6]}},bed};
    assign audio_enable = controls[6] && active && !reset;
    assign audio_high = !audio_enable || carrier < duty;
    // Amber pause, green run, cyan rain, violet storm.
    assign rgb = !active || carrier >= 24 ? 0 : !running ? 3'b110 :
                 weather == 2 ? 3'b101 : weather == 1 ? 3'b011 : 3'b010;
    always @(negedge clk) begin
        if (reset) begin
            winter <= 0; status <= 0; carrier <= 0; noise <= 16'h37af;
            phase <= 0; pitch <= 0; envelope <= 0; wind <= 0;
        end else begin
            if (write) begin
                status <= command[6:0];
                winter <= command[9];
            end
            carrier <= carrier + 1'b1;
            phase <= phase + pitch;
            if (carrier == 0) begin
                noise <= {noise[14:0], noise[15] ^ noise[13] ^ noise[12] ^ noise[10]};
                // Low-pass noise, two strengths. Keep the PWM centred at silence.
                if (winter)
                    wind <= wind - (wind >>> 3) + (noise[0] ? 7'sd1 : -7'sd1);
                else
                    wind <= wind - (wind >>> 2) + (noise[0] ? 7'sd3 : -7'sd3);
            end
            if (write ? !command[0] : !active) envelope <= 0;
            else if (write && command[8]) begin
                pitch <= 351; envelope <= 240;
            end else if (sprout && envelope < 80) begin
                pitch <= 590; envelope <= 192;
            end else if (write && command[7]) begin
                pitch <= 220 + {command[6:4],6'b0}; envelope <= 112;
            end else if (sample && envelope != 0) envelope <= envelope - 1'b1;
        end
    end
endmodule
