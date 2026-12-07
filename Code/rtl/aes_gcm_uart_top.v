// Top-level FPGA wrapper with dynamic UART Host Interface.
// Connects to PC via Nexys A7 Micro-USB port (FTDI USB-UART).
module aes_gcm_uart_top (
    input  wire clk,         // 100 MHz oscillator (Pin E3)
    input  wire rstn,        // CPU Reset button (Pin C12, Active Low)
    input  wire uart_rx_i,   // UART RX from PC (Pin C4)
    output wire uart_tx_o,   // UART TX to PC (Pin D4)
    output reg  led_active,  // LED0 (Pin H17) - Flashes when processing
    output reg  led_tag_ok,  // LED1 (Pin K15) - Tag verified successfully
    output reg  led_error,   // LED2 (Pin J13) - Frame error / Auth failure
    output wire [7:0] an,    // 7-segment digit anodes (active-low)
    output wire [6:0] seg,   // 7-segment cathodes CA-CG (active-low)
    output wire       dp     // 7-segment decimal point (active-low)
);
    wire rst_n = rstn;

    // UART Physical Layer
    wire       rx_valid;
    wire [7:0] rx_data;
    reg        tx_valid;
    reg  [7:0] tx_data;
    wire       tx_ready;

    uart_rx u_rx (
        .clk   (clk),
        .rst_n (rst_n),
        .rxd   (uart_rx_i),
        .valid (rx_valid),
        .data  (rx_data)
    );

    uart_tx u_tx (
        .clk   (clk),
        .rst_n (rst_n),
        .valid (tx_valid),
        .data  (tx_data),
        .ready (tx_ready),
        .txd   (uart_tx_o)
    );

    // AES-GCM Core Interconnects
    reg          gcm_start;
    reg          gcm_encrypt;
    reg  [127:0] gcm_key;
    reg  [95:0]  gcm_iv;
    reg  [127:0] gcm_tag_in;

    reg          gcm_aad_valid;
    wire         gcm_aad_ready;
    reg          gcm_aad_last;
    reg  [127:0] gcm_aad_blk;
    reg  [4:0]   gcm_aad_nbytes;

    reg          gcm_data_valid;
    wire         gcm_data_ready;
    reg          gcm_data_last;
    reg  [127:0] gcm_data_blk;
    reg  [4:0]   gcm_data_nbytes;

    wire         gcm_out_valid;
    wire [127:0] gcm_out_blk;
    wire         gcm_out_last;
    wire [4:0]   gcm_out_nbytes;
    wire [127:0] gcm_tag_out;
    wire         gcm_tag_ok;
    wire         gcm_done;
    wire         gcm_busy;

    aes_gcm u_core (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (gcm_start),
        .encrypt     (gcm_encrypt),
        .key         (gcm_key),
        .iv          (gcm_iv),
        .tag_in      (gcm_tag_in),
        .aad_valid   (gcm_aad_valid),
        .aad_ready   (gcm_aad_ready),
        .aad_last    (gcm_aad_last),
        .aad_blk     (gcm_aad_blk),
        .aad_nbytes  (gcm_aad_nbytes),
        .data_valid  (gcm_data_valid),
        .data_ready  (gcm_data_ready),
        .data_last   (gcm_data_last),
        .data_blk    (gcm_data_blk),
        .data_nbytes (gcm_data_nbytes),
        .out_valid   (gcm_out_valid),
        .out_blk     (gcm_out_blk),
        .out_last    (gcm_out_last),
        .out_nbytes  (gcm_out_nbytes),
        .tag_out     (gcm_tag_out),
        .tag_ok      (gcm_tag_ok),
        .done        (gcm_done),
        .busy        (gcm_busy)
    );

    // Protocol Parser State Machine
    localparam [4:0]
        P_SYNC0     = 5'd0,
        P_SYNC1     = 5'd1,
        P_CMD       = 5'd2,
        P_KEY       = 5'd3,
        P_IV        = 5'd4,
        P_AAD_LEN   = 5'd5,
        P_DATA_LEN  = 5'd6,
        P_TAG_IN    = 5'd7,
        P_START_GCM = 5'd8,
        P_RECV_AAD  = 5'd9,
        P_RECV_DATA = 5'd10,
        P_WAIT_DONE = 5'd11,
        P_RESP_HDR0      = 5'd12,
        P_RESP_WAIT_HDR0 = 5'd13,
        P_RESP_HDR1      = 5'd14,
        P_RESP_WAIT_HDR1 = 5'd15,
        P_RESP_STAT      = 5'd16,
        P_RESP_WAIT_STAT = 5'd17,
        P_RESP_TAG       = 5'd18,
        P_RESP_WAIT_TAG  = 5'd19,
        P_RESP_DATA      = 5'd20,
        P_RESP_WAIT_DATA = 5'd21;

    reg [4:0]  state;
    reg [4:0]  byte_idx;
    reg [15:0] aad_len;
    reg [15:0] aad_rem;
    reg [31:0] data_len;
    reg [31:0] data_rem;

    reg [127:0] blk_accum;
    reg [3:0]   blk_bytes;

    // 16-block (256-byte) distributed RAM buffer for output data blocks
    (* ram_style = "distributed" *) reg [127:0] out_buf [0:15];
    reg [3:0]   buf_wr_ptr;
    reg [3:0]   buf_rd_ptr;
    reg [31:0]  resp_bytes_rem;

    reg [127:0] tx_shift_blk;
    reg [4:0]   tx_byte_cnt;

    // 7-Segment Display Controller Interface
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

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= P_SYNC0;
            byte_idx       <= 5'd0;
            aad_len        <= 16'd0;
            aad_rem        <= 16'd0;
            data_len       <= 32'd0;
            data_rem       <= 32'd0;
            gcm_start      <= 1'b0;
            gcm_encrypt    <= 1'b1;
            gcm_key        <= 128'b0;
            gcm_iv         <= 96'b0;
            gcm_tag_in     <= 128'b0;
            gcm_aad_valid  <= 1'b0;
            gcm_aad_last   <= 1'b0;
            gcm_aad_blk    <= 128'b0;
            gcm_aad_nbytes <= 5'd0;
            gcm_data_valid <= 1'b0;
            gcm_data_last  <= 1'b0;
            gcm_data_blk   <= 128'b0;
            gcm_data_nbytes<= 5'd0;
            tx_valid       <= 1'b0;
            tx_data        <= 8'd0;
            buf_wr_ptr     <= 4'd0;
            buf_rd_ptr     <= 4'd0;
            resp_bytes_rem <= 32'd0;
            blk_accum      <= 128'b0;
            blk_bytes      <= 4'd0;
            tx_shift_blk   <= 128'b0;
            tx_byte_cnt    <= 5'd0;
            led_active     <= 1'b0;
            led_tag_ok     <= 1'b0;
            led_error      <= 1'b0;
            display_state  <= DISP_WAIT;
        end else begin
            gcm_start <= 1'b0;
            if (tx_ready && tx_valid)
                tx_valid <= 1'b0;

            // Capture output blocks into FIFO buffer
            if (gcm_out_valid) begin
                out_buf[buf_wr_ptr] <= gcm_out_blk;
                buf_wr_ptr          <= buf_wr_ptr + 4'd1;
            end

            case (state)
                P_SYNC0: begin
                    led_active <= 1'b0;
                    if (rx_valid && (rx_data == 8'h55))
                        state <= P_SYNC1;
                end

                P_SYNC1: begin
                    if (rx_valid) begin
                        if (rx_data == 8'hAA) begin
                            led_active    <= 1'b1;
                            display_state <= DISP_BUSY;
                            buf_wr_ptr    <= 4'd0;
                            state         <= P_CMD;
                        end else begin
                            state <= P_SYNC0;
                        end
                    end
                end

                P_CMD: begin
                    if (rx_valid) begin
                        gcm_encrypt <= (rx_data == 8'h01); // 0x01=Enc, 0x02=Dec
                        byte_idx    <= 5'd0;
                        state       <= P_KEY;
                    end
                end

                P_KEY: begin
                    if (rx_valid) begin
                        gcm_key  <= {gcm_key[119:0], rx_data};
                        byte_idx <= byte_idx + 5'd1;
                        if (byte_idx == 5'd15) begin
                            byte_idx <= 5'd0;
                            state    <= P_IV;
                        end
                    end
                end

                P_IV: begin
                    if (rx_valid) begin
                        gcm_iv   <= {gcm_iv[87:0], rx_data};
                        byte_idx <= byte_idx + 5'd1;
                        if (byte_idx == 5'd11) begin
                            byte_idx <= 5'd0;
                            state    <= P_AAD_LEN;
                        end
                    end
                end

                P_AAD_LEN: begin
                    if (rx_valid) begin
                        aad_len  <= {aad_len[7:0], rx_data};
                        byte_idx <= byte_idx + 5'd1;
                        if (byte_idx == 5'd1) begin
                            byte_idx <= 5'd0;
                            state    <= P_DATA_LEN;
                        end
                    end
                end

                P_DATA_LEN: begin
                    if (rx_valid) begin
                        data_len <= {data_len[23:0], rx_data};
                        byte_idx <= byte_idx + 5'd1;
                        if (byte_idx == 5'd3) begin
                            byte_idx <= 5'd0;
                            if (!gcm_encrypt) begin
                                state <= P_TAG_IN; // Decrypt expects 16-byte tag input
                            end else begin
                                state <= P_START_GCM;
                            end
                        end
                    end
                end

                P_TAG_IN: begin
                    if (rx_valid) begin
                        gcm_tag_in <= {gcm_tag_in[119:0], rx_data};
                        byte_idx   <= byte_idx + 5'd1;
                        if (byte_idx == 5'd15)
                            state <= P_START_GCM;
                    end
                end

                P_START_GCM: begin
                    gcm_start <= 1'b1;
                    aad_rem   <= aad_len;
                    data_rem  <= data_len;
                    blk_bytes <= 4'd0;
                    blk_accum <= 128'b0;
                    state     <= P_RECV_AAD;
                end

                P_RECV_AAD: begin
                    if (aad_rem == 16'd0) begin
                        // Empty AAD: send dummy 0-byte block
                        if (gcm_aad_ready) begin
                            gcm_aad_blk    <= 128'b0;
                            gcm_aad_nbytes <= 5'd0;
                            gcm_aad_last   <= 1'b1;
                            gcm_aad_valid  <= 1'b1;
                            state          <= P_RECV_DATA;
                        end
                    end else if (rx_valid) begin
                        blk_accum <= {blk_accum[119:0], rx_data};
                        blk_bytes <= blk_bytes + 4'd1;
                        aad_rem   <= aad_rem - 16'd1;

                        if ((blk_bytes == 4'd15) || (aad_rem == 16'd1)) begin
                            // Wait for core to accept block
                            gcm_aad_blk    <= (blk_bytes == 4'd15) ? {blk_accum[119:0], rx_data}
                                                                   : ({blk_accum[119:0], rx_data} << (8*(15 - blk_bytes)));
                            gcm_aad_nbytes <= blk_bytes + 5'd1;
                            gcm_aad_last   <= (aad_rem == 16'd1);
                            gcm_aad_valid  <= 1'b1;
                            blk_bytes      <= 4'd0;
                            blk_accum      <= 128'b0;
                            if (aad_rem == 16'd1)
                                state <= P_RECV_DATA;
                        end
                    end

                    if (gcm_aad_valid && gcm_aad_ready)
                        gcm_aad_valid <= 1'b0;
                end

                P_RECV_DATA: begin
                    if (gcm_aad_valid && gcm_aad_ready)
                        gcm_aad_valid <= 1'b0;

                    if (data_rem == 32'd0) begin
                        // Empty data payload
                        if (gcm_data_ready) begin
                            gcm_data_blk    <= 128'b0;
                            gcm_data_nbytes <= 5'd0;
                            gcm_data_last   <= 1'b1;
                            gcm_data_valid  <= 1'b1;
                            state           <= P_WAIT_DONE;
                        end
                    end else if (rx_valid) begin
                        blk_accum <= {blk_accum[119:0], rx_data};
                        blk_bytes <= blk_bytes + 4'd1;
                        data_rem  <= data_rem - 32'd1;

                        if ((blk_bytes == 4'd15) || (data_rem == 32'd1)) begin
                            gcm_data_blk    <= (blk_bytes == 4'd15) ? {blk_accum[119:0], rx_data}
                                                                    : ({blk_accum[119:0], rx_data} << (8*(15 - blk_bytes)));
                            gcm_data_nbytes <= blk_bytes + 5'd1;
                            gcm_data_last   <= (data_rem == 32'd1);
                            gcm_data_valid  <= 1'b1;
                            blk_bytes       <= 4'd0;
                            blk_accum       <= 128'b0;
                            if (data_rem == 32'd1)
                                state <= P_WAIT_DONE;
                        end
                    end

                    if (gcm_data_valid && gcm_data_ready)
                        gcm_data_valid <= 1'b0;
                end

                P_WAIT_DONE: begin
                    if (gcm_data_valid && gcm_data_ready)
                        gcm_data_valid <= 1'b0;

                    if (gcm_done) begin
                        led_tag_ok     <= gcm_encrypt ? 1'b1 : gcm_tag_ok;
                        led_error      <= gcm_encrypt ? 1'b0 : !gcm_tag_ok;
                        display_state  <= gcm_encrypt ? DISP_DONE : (gcm_tag_ok ? DISP_PASS : DISP_FAIL);
                        buf_rd_ptr     <= 4'd0;
                        resp_bytes_rem <= data_len;
                        state          <= P_RESP_HDR0;
                    end
                end

                P_RESP_HDR0: begin
                    if (tx_ready && !tx_valid) begin
                        tx_data  <= 8'h55;
                        tx_valid <= 1'b1;
                        state    <= P_RESP_WAIT_HDR0;
                    end
                end

                P_RESP_WAIT_HDR0: begin
                    if (!tx_ready) // Transmission started
                        state <= P_RESP_HDR1;
                end

                P_RESP_HDR1: begin
                    if (tx_ready && !tx_valid) begin
                        tx_data  <= 8'hAA;
                        tx_valid <= 1'b1;
                        state    <= P_RESP_WAIT_HDR1;
                    end
                end

                P_RESP_WAIT_HDR1: begin
                    if (!tx_ready)
                        state <= P_RESP_STAT;
                end

                P_RESP_STAT: begin
                    if (tx_ready && !tx_valid) begin
                        tx_data      <= (gcm_encrypt || gcm_tag_ok) ? 8'h00 : 8'h01; // 0x00=Success, 0x01=Auth Failed
                        tx_valid     <= 1'b1;
                        tx_shift_blk <= gcm_tag_out;
                        tx_byte_cnt  <= 5'd16;
                        state        <= P_RESP_WAIT_STAT;
                    end
                end

                P_RESP_WAIT_STAT: begin
                    if (!tx_ready)
                        state <= P_RESP_TAG;
                end

                P_RESP_TAG: begin
                    if (tx_ready && !tx_valid) begin
                        if (tx_byte_cnt > 5'd0) begin
                            tx_data      <= tx_shift_blk[127:120];
                            tx_shift_blk <= {tx_shift_blk[119:0], 8'd0};
                            tx_valid     <= 1'b1;
                            tx_byte_cnt  <= tx_byte_cnt - 5'd1;
                            state        <= P_RESP_WAIT_TAG;
                        end else begin
                            state <= P_RESP_DATA;
                        end
                    end
                end

                P_RESP_WAIT_TAG: begin
                    if (!tx_ready)
                        state <= P_RESP_TAG;
                end

                P_RESP_DATA: begin
                    if (tx_ready && !tx_valid) begin
                        if (tx_byte_cnt > 5'd0) begin
                            tx_data      <= tx_shift_blk[127:120];
                            tx_shift_blk <= {tx_shift_blk[119:0], 8'd0};
                            tx_valid     <= 1'b1;
                            tx_byte_cnt  <= tx_byte_cnt - 5'd1;
                            state        <= P_RESP_WAIT_DATA;
                        end else if (resp_bytes_rem > 32'd0) begin
                            tx_shift_blk <= out_buf[buf_rd_ptr];
                            buf_rd_ptr   <= buf_rd_ptr + 4'd1;
                            if (resp_bytes_rem >= 32'd16) begin
                                tx_byte_cnt    <= 5'd16;
                                resp_bytes_rem <= resp_bytes_rem - 32'd16;
                            end else begin
                                tx_byte_cnt    <= resp_bytes_rem[4:0];
                                resp_bytes_rem <= 32'd0;
                            end
                        end else begin
                            state <= P_SYNC0; // Transmission complete, ready for next packet
                        end
                    end
                end

                P_RESP_WAIT_DATA: begin
                    if (!tx_ready)
                        state <= P_RESP_DATA;
                end

                default: state <= P_SYNC0;
            endcase
        end
    end
endmodule
