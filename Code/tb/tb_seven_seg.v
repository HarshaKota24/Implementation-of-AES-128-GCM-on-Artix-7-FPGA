// ----------------------------------------------------------------------------
// Self-checking testbench for seven_segment_ctrl module
// ----------------------------------------------------------------------------

`timescale 1ns / 1ps

module tb_seven_seg;
    reg clk;
    reg rst_n;
    reg [2:0] display_state;
    wire [7:0] an;
    wire [6:0] seg;
    wire dp;

    // 100 MHz clock
    initial clk = 1'b0;
    always #5 clk = ~clk;

    seven_segment_ctrl u_dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .display_state (display_state),
        .an            (an),
        .seg           (seg),
        .dp            (dp)
    );

    // Character constants for verification
    localparam [6:0]
        CHAR_DASH  = 7'b011_1111,
        CHAR_A     = 7'b000_1000,
        CHAR_E     = 7'b000_0110,
        CHAR_S     = 7'b001_0010,
        CHAR_W     = 7'b100_0001,
        CHAR_I     = 7'b111_1001,
        CHAR_T     = 7'b000_0111,
        CHAR_D     = 7'b010_0001,
        CHAR_O     = 7'b100_0000,
        CHAR_N     = 7'b010_1011,
        CHAR_B     = 7'b000_0011,
        CHAR_U     = 7'b100_0001,
        CHAR_Y     = 7'b001_0001,
        CHAR_P     = 7'b000_1100,
        CHAR_F     = 7'b000_1110,
        CHAR_L     = 7'b100_0111;

    initial begin
        $display("=== Starting 7-Segment Controller Verification ===");
        rst_n = 1'b0;
        display_state = 3'd0; // DISP_WAIT
        #20;
        rst_n = 1'b1;
        #20;

        // Verify DISP_WAIT: "AES-WAIt"
        // Digit 7 is 'A', Digit 6 is 'E', Digit 5 is 'S', Digit 4 is '-'
        // Digit 3 is 'W', Digit 2 is 'A', Digit 1 is 'I', Digit 0 is 't'
        display_state = 3'd0;
        #10;
        if (u_dut.char_map[7] !== CHAR_A || u_dut.char_map[6] !== CHAR_E ||
            u_dut.char_map[5] !== CHAR_S || u_dut.char_map[4] !== CHAR_DASH ||
            u_dut.char_map[3] !== CHAR_W || u_dut.char_map[2] !== CHAR_A ||
            u_dut.char_map[1] !== CHAR_I || u_dut.char_map[0] !== CHAR_T) begin
            $display("FAILED: DISP_WAIT decoding mismatch!");
            $fatal(1);
        end else begin
            $display("[PASS] DISP_WAIT decodes to AES-WAIT");
        end

        // Verify DISP_BUSY: "AES-bUSY"
        display_state = 3'd1;
        #10;
        if (u_dut.char_map[3] !== CHAR_B || u_dut.char_map[2] !== CHAR_U ||
            u_dut.char_map[1] !== CHAR_S || u_dut.char_map[0] !== CHAR_Y) begin
            $display("FAILED: DISP_BUSY decoding mismatch!");
            $fatal(1);
        end else begin
            $display("[PASS] DISP_BUSY decodes to AES-BUSY");
        end

        // Verify DISP_DONE: "AES-dOnE"
        display_state = 3'd2;
        #10;
        if (u_dut.char_map[3] !== CHAR_D || u_dut.char_map[2] !== CHAR_O ||
            u_dut.char_map[1] !== CHAR_N || u_dut.char_map[0] !== CHAR_E) begin
            $display("FAILED: DISP_DONE decoding mismatch!");
            $fatal(1);
        end else begin
            $display("[PASS] DISP_DONE decodes to AES-DONE");
        end

        // Verify DISP_PASS: "AES-PASS"
        display_state = 3'd3;
        #10;
        if (u_dut.char_map[3] !== CHAR_P || u_dut.char_map[2] !== CHAR_A ||
            u_dut.char_map[1] !== CHAR_S || u_dut.char_map[0] !== CHAR_S) begin
            $display("FAILED: DISP_PASS decoding mismatch!");
            $fatal(1);
        end else begin
            $display("[PASS] DISP_PASS decodes to AES-PASS");
        end

        // Verify DISP_FAIL: "AES-FAIL"
        display_state = 3'd4;
        #10;
        if (u_dut.char_map[3] !== CHAR_F || u_dut.char_map[2] !== CHAR_A ||
            u_dut.char_map[1] !== CHAR_I || u_dut.char_map[0] !== CHAR_L) begin
            $display("FAILED: DISP_FAIL decoding mismatch!");
            $fatal(1);
        end else begin
            $display("[PASS] DISP_FAIL decodes to AES-FAIL");
        end

        $display("=== ALL 7-SEGMENT CONTROLLER TESTS PASSED ===");
        $finish;
    end

endmodule
