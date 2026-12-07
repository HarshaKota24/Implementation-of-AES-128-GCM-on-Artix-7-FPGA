`timescale 1ns/1ps

module tb_uart_accelerator;
    reg clk;
    reg rstn;
    wire uart_rx_i;
    wire uart_tx_o;
    wire led_active;
    wire led_tag_ok;
    wire led_error;
    wire [7:0] an;
    wire [6:0] seg;
    wire       dp;

    // 100 MHz clock (10 ns period)
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Testbench UART TX (Host -> FPGA)
    reg        host_tx_valid;
    reg  [7:0] host_tx_data;
    wire       host_tx_ready;

    uart_tx host_uart_tx (
        .clk   (clk),
        .rst_n (rstn),
        .valid (host_tx_valid),
        .data  (host_tx_data),
        .ready (host_tx_ready),
        .txd   (uart_rx_i)
    );

    // Testbench UART RX (FPGA -> Host)
    wire       host_rx_valid;
    wire [7:0] host_rx_data;

    uart_rx host_uart_rx (
        .clk   (clk),
        .rst_n (rstn),
        .rxd   (uart_tx_o),
        .valid (host_rx_valid),
        .data  (host_rx_data)
    );

    // Instantiate DUT
    aes_gcm_uart_top dut (
        .clk         (clk),
        .rstn        (rstn),
        .uart_rx_i  (uart_rx_i),
        .uart_tx_o  (uart_tx_o),
        .led_active  (led_active),
        .led_tag_ok  (led_tag_ok),
        .led_error   (led_error),
        .an          (an),
        .seg         (seg),
        .dp          (dp)
    );

    task send_host_byte(input [7:0] b);
        begin
            while (!host_tx_ready) @(posedge clk);
            host_tx_data  <= b;
            host_tx_valid <= 1'b1;
            @(posedge clk);
            host_tx_valid <= 1'b0;
            @(posedge clk);
        end
    endtask

    task recv_host_byte(output [7:0] b);
        begin
            while (!host_rx_valid) @(posedge clk);
            b = host_rx_data;
            @(posedge clk);
        end
    endtask

    reg [7:0] resp_hdr0, resp_hdr1, resp_stat;
    reg [7:0] tmp_byte;
    reg [127:0] resp_tag;
    reg [127:0] resp_ct;
    integer k;

    initial begin
        rstn          = 1'b0;
        host_tx_valid = 1'b0;
        host_tx_data  = 8'h00;
        #200;
        rstn          = 1'b1;
        #1000;

        $display("=== TB_UART: Testing Dynamic Encryption Packet over Synchronized UART Transceivers ===");
        // Send NIST TC2:
        send_host_byte(8'h55);
        send_host_byte(8'hAA);
        send_host_byte(8'h01); // Encrypt

        // 16 bytes key
        repeat (16) send_host_byte(8'h00);

        // 12 bytes IV
        repeat (12) send_host_byte(8'h00);

        // AAD Len = 0
        send_host_byte(8'h00);
        send_host_byte(8'h00);

        // Data Len = 16
        send_host_byte(8'h00);
        send_host_byte(8'h00);
        send_host_byte(8'h00);
        send_host_byte(8'h10);

        // 16 bytes Plaintext
        repeat (16) send_host_byte(8'h00);

        // Receive response
        recv_host_byte(resp_hdr0);
        recv_host_byte(resp_hdr1);
        recv_host_byte(resp_stat);

        $display("  Response Header: %02h %02h, Status: %02h", resp_hdr0, resp_hdr1, resp_stat);

        resp_tag = 128'b0;
        for (k = 0; k < 16; k = k + 1) begin
            recv_host_byte(tmp_byte);
            resp_tag = {resp_tag[119:0], tmp_byte};
        end

        resp_ct = 128'b0;
        for (k = 0; k < 16; k = k + 1) begin
            recv_host_byte(tmp_byte);
            resp_ct = {resp_ct[119:0], tmp_byte};
        end

        $display("  Received Ciphertext: %032h", resp_ct);
        $display("  Received Tag       : %032h", resp_tag);

        if (resp_ct === 128'h0388dace60b6a392f328c2b971b2fe78 &&
            resp_tag === 128'hab6e47d42cec13bdf53a67b21257bddf &&
            resp_stat === 8'h00) begin
            $display("=== TB_UART: ALL PASS! End-to-end hardware-in-the-loop verified. ===");
            $finish;
        end else begin
            $display("=== TB_UART: FAILED mismatch on output! ===");
            $fatal(1);
        end
    end

    // Watchdog
    initial begin
        #20_000_000;
        $display("=== TB_UART: TIMEOUT ===");
        $fatal(1);
    end
endmodule
