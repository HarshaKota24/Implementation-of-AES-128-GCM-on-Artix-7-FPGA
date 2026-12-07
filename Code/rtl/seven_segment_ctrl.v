// ----------------------------------------------------------------------------
// 8-Digit 7-Segment Display Controller for Digilent Nexys A7-100T
// Multiplexes 8 active-low digits and 7 active-low cathodes (CA-CG + DP).
// ----------------------------------------------------------------------------

`timescale 1ns / 1ps

module seven_segment_ctrl (
    input  wire       clk,           // 100 MHz system clock
    input  wire       rst_n,         // Active-low asynchronous reset
    input  wire [2:0] display_state, // State code:
                                     //   0: AES-WAIT
                                     //   1: AES-BUSY
                                     //   2: AES-DONE
                                     //   3: AES-PASS
                                     //   4: AES-FAIL
    output reg  [7:0] an,            // Active-low digit anodes: an[7] is leftmost, an[0] is rightmost
    output reg  [6:0] seg,           // Active-low cathodes: seg[0]=CA, seg[1]=CB, ..., seg[6]=CG
    output reg        dp             // Active-low decimal point
);

    // State definitions
    localparam [2:0]
        DISP_WAIT = 3'd0,
        DISP_BUSY = 3'd1,
        DISP_DONE = 3'd2,
        DISP_PASS = 3'd3,
        DISP_FAIL = 3'd4;

    // 7-Segment Active-Low Character Encodings (seg[6:0] = {cg, cf, ce, cd, cc, cb, ca})
    // 0 = Segment ON, 1 = Segment OFF
    localparam [6:0]
        CHAR_BLANK = 7'b111_1111, // All OFF
        CHAR_DASH  = 7'b011_1111, // '-' (middle segment g only)
        CHAR_A     = 7'b000_1000, // 'A' (a, b, c, e, f, g)
        CHAR_E     = 7'b000_0110, // 'E' (a, d, e, f, g)
        CHAR_S     = 7'b001_0010, // 'S' (a, c, d, f, g)
        CHAR_W     = 7'b100_0001, // 'W' (rendered as 'U': b, c, d, e, f)
        CHAR_I     = 7'b111_1001, // 'I' (b, c)
        CHAR_T     = 7'b000_0111, // 't' (d, e, f, g)
        CHAR_D     = 7'b010_0001, // 'd' (b, c, d, e, g)
        CHAR_O     = 7'b100_0000, // 'O' (a, b, c, d, e, f)
        CHAR_N     = 7'b010_1011, // 'n' (c, e, g)
        CHAR_B     = 7'b000_0011, // 'b' (c, d, e, f, g)
        CHAR_U     = 7'b100_0001, // 'U' (b, c, d, e, f)
        CHAR_Y     = 7'b001_0001, // 'Y' (b, c, d, f, g)
        CHAR_P     = 7'b000_1100, // 'P' (a, b, e, f, g)
        CHAR_F     = 7'b000_1110, // 'F' (a, e, f, g)
        CHAR_L     = 7'b100_0111; // 'L' (d, e, f)

    // Clock divider for multiplexing
    // 100 MHz / 2^17 ~= 763 Hz total cycle frequency (~95 Hz per digit refresh rate)
    reg [16:0] refresh_counter;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            refresh_counter <= 17'd0;
        else
            refresh_counter <= refresh_counter + 17'd1;
    end

    wire [2:0] digit_sel = refresh_counter[16:14];

    // Decode 8 characters based on selected display state
    reg [6:0] char_map [0:7];

    always @(*) begin
        case (display_state)
            DISP_WAIT: begin
                // "AES-WAIt"
                char_map[7] = CHAR_A;
                char_map[6] = CHAR_E;
                char_map[5] = CHAR_S;
                char_map[4] = CHAR_DASH;
                char_map[3] = CHAR_W;
                char_map[2] = CHAR_A;
                char_map[1] = CHAR_I;
                char_map[0] = CHAR_T;
            end

            DISP_BUSY: begin
                // "AES-bUSY"
                char_map[7] = CHAR_A;
                char_map[6] = CHAR_E;
                char_map[5] = CHAR_S;
                char_map[4] = CHAR_DASH;
                char_map[3] = CHAR_B;
                char_map[2] = CHAR_U;
                char_map[1] = CHAR_S;
                char_map[0] = CHAR_Y;
            end

            DISP_DONE: begin
                // "AES-dOnE"
                char_map[7] = CHAR_A;
                char_map[6] = CHAR_E;
                char_map[5] = CHAR_S;
                char_map[4] = CHAR_DASH;
                char_map[3] = CHAR_D;
                char_map[2] = CHAR_O;
                char_map[1] = CHAR_N;
                char_map[0] = CHAR_E;
            end

            DISP_PASS: begin
                // "AES-PASS"
                char_map[7] = CHAR_A;
                char_map[6] = CHAR_E;
                char_map[5] = CHAR_S;
                char_map[4] = CHAR_DASH;
                char_map[3] = CHAR_P;
                char_map[2] = CHAR_A;
                char_map[1] = CHAR_S;
                char_map[0] = CHAR_S;
            end

            DISP_FAIL: begin
                // "AES-FAIL"
                char_map[7] = CHAR_A;
                char_map[6] = CHAR_E;
                char_map[5] = CHAR_S;
                char_map[4] = CHAR_DASH;
                char_map[3] = CHAR_F;
                char_map[2] = CHAR_A;
                char_map[1] = CHAR_I;
                char_map[0] = CHAR_L;
            end

            default: begin
                // Default: "AES-WAIt"
                char_map[7] = CHAR_A;
                char_map[6] = CHAR_E;
                char_map[5] = CHAR_S;
                char_map[4] = CHAR_DASH;
                char_map[3] = CHAR_W;
                char_map[2] = CHAR_A;
                char_map[1] = CHAR_I;
                char_map[0] = CHAR_T;
            end
        endcase
    end

    // Anode and cathode multiplexing register stage
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            an  <= 8'hFF;
            seg <= 7'h7F;
            dp  <= 1'b1;
        end else begin
            // Active-low 1-of-8 anode decoder
            case (digit_sel)
                3'd0: an <= 8'b1111_1110; // Digit 0 (rightmost)
                3'd1: an <= 8'b1111_1101; // Digit 1
                3'd2: an <= 8'b1111_1011; // Digit 2
                3'd3: an <= 8'b1111_0111; // Digit 3
                3'd4: an <= 8'b1110_1111; // Digit 4
                3'd5: an <= 8'b1101_1111; // Digit 5
                3'd6: an <= 8'b1011_1111; // Digit 6
                3'd7: an <= 8'b0111_1111; // Digit 7 (leftmost)
            endcase

            // Output cathode pattern for current digit
            seg <= char_map[digit_sel];

            // Decimal point: off (high)
            dp  <= 1'b1;
        end
    end

endmodule
