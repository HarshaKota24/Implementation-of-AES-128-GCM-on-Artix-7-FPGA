// Synthesis wrapper for xc7a100tcsg324-1 (Nexys A7-100T).
// After reset (or start_btn), runs NIST/McGrew GCM Test Case 2 and lights LEDs.
module aes_gcm_fpga_top (
    input  wire clk,
    input  wire rstn,
    input  wire start_btn,
    output reg  led_done,
    output reg  led_tag_ok,
    output reg  led_match,
    output wire [7:0] an,
    output wire [6:0] seg,
    output wire       dp
);
    localparam [127:0] TC_KEY = 128'h0;
    localparam [95:0]  TC_IV  = 96'h0;
    localparam [127:0] TC_PT  = 128'h0;
    localparam [127:0] TC_CT  = 128'h0388dace60b6a392f328c2b971b2fe78;
    localparam [127:0] TC_TAG = 128'hab6e47d42cec13bdf53a67b21257bddf;

    localparam [1:0]
        ST_WAIT = 2'd0,
        ST_AAD  = 2'd1,
        ST_DATA = 2'd2,
        ST_HOLD = 2'd3;

    wire rst_n = rstn;

    reg         start;
    wire        aad_ready;
    reg         aad_valid;
    wire        data_ready;
    reg         data_valid;
    wire        out_valid;
    wire [127:0] out_blk;
    wire [127:0] tag_out;
    wire        tag_ok;
    wire        done;
    wire        busy;

    reg [1:0]   st;
    reg         started;
    reg [127:0] out_cap;
    reg         start_btn_q;
    wire        start_pulse = start_btn & ~start_btn_q;

    // 7-Segment Display Controller
    localparam [2:0]
        DISP_WAIT = 3'd0,
        DISP_BUSY = 3'd1,
        DISP_DONE = 3'd2,
        DISP_PASS = 3'd3,
        DISP_FAIL = 3'd4;

    reg [2:0] display_state;

    seven_segment_ctrl u_7seg (
        .clk           (clk),
        .rst_n         (rst_n),
        .display_state (display_state),
        .an            (an),
        .seg           (seg),
        .dp            (dp)
    );

    aes_gcm u_gcm (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (start),
        .encrypt     (1'b1),
        .key         (TC_KEY),
        .iv          (TC_IV),
        .tag_in      (TC_TAG),
        .aad_valid   (aad_valid),
        .aad_ready   (aad_ready),
        .aad_last    (1'b1),
        .aad_blk     (128'b0),
        .aad_nbytes  (5'd0),
        .data_valid  (data_valid),
        .data_ready  (data_ready),
        .data_last   (1'b1),
        .data_blk    (TC_PT),
        .data_nbytes (5'd16),
        .out_valid   (out_valid),
        .out_blk     (out_blk),
        .out_last    (),
        .out_nbytes  (),
        .tag_out     (tag_out),
        .tag_ok      (tag_ok),
        .done        (done),
        .busy        (busy)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st          <= ST_WAIT;
            start       <= 1'b0;
            aad_valid   <= 1'b0;
            data_valid  <= 1'b0;
            started     <= 1'b0;
            out_cap     <= 128'b0;
            led_done    <= 1'b0;
            led_tag_ok  <= 1'b0;
            led_match     <= 1'b0;
            start_btn_q   <= 1'b0;
            display_state <= DISP_WAIT;
        end else begin
            start_btn_q <= start_btn;
            start       <= 1'b0;

            if (out_valid)
                out_cap <= out_blk;

            case (st)
                ST_WAIT: begin
                    if (!started || start_pulse) begin
                        start         <= 1'b1;
                        started       <= 1'b1;
                        led_done      <= 1'b0;
                        display_state <= DISP_BUSY;
                        st            <= ST_AAD;
                    end
                end
                ST_AAD: begin
                    aad_valid <= 1'b1;
                    if (aad_valid && aad_ready) begin
                        aad_valid <= 1'b0;
                        st        <= ST_DATA;
                    end
                end
                ST_DATA: begin
                    data_valid <= 1'b1;
                    if (data_valid && data_ready) begin
                        data_valid <= 1'b0;
                        st         <= ST_HOLD;
                    end
                end
                ST_HOLD: begin
                    if (done) begin
                        led_done      <= 1'b1;
                        led_tag_ok    <= tag_ok;
                        led_match     <= (out_cap == TC_CT) && (tag_out == TC_TAG);
                        display_state <= ((out_cap == TC_CT) && (tag_out == TC_TAG)) ? DISP_DONE : DISP_FAIL;
                        st            <= ST_WAIT;
                    end
                end
                default: st <= ST_WAIT;
            endcase
        end
    end
endmodule
