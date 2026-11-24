`timescale 1ns/1ps

module tb_uart_loopback;
    reg clk;
    reg rst_n;
    reg tx_valid;
    reg [7:0] tx_data;
    wire tx_ready;
    wire line;
    wire rx_valid;
    wire [7:0] rx_data;

    initial clk = 0; always #5 clk = ~clk;

    uart_tx u_tx (
        .clk(clk), .rst_n(rst_n), .valid(tx_valid), .data(tx_data), .ready(tx_ready), .txd(line)
    );

    uart_rx u_rx (
        .clk(clk), .rst_n(rst_n), .rxd(line), .valid(rx_valid), .data(rx_data)
    );

    task send_test(input [7:0] val);
        begin
            while (!tx_ready) @(posedge clk);
            tx_data  <= val;
            tx_valid <= 1'b1;
            @(posedge clk);
            tx_valid <= 1'b0;
            while (!rx_valid) @(posedge clk);
            $display("SENT: %02h, RECV: %02h", val, rx_data);
            if (rx_data !== val) $fatal(1);
        end
    endtask

    initial begin
        rst_n = 0; tx_valid = 0; tx_data = 0;
        #100; rst_n = 1; #100;

        send_test(8'h55);
        send_test(8'hAA);
        send_test(8'h01);
        send_test(8'h10);
        $display("LOOPBACK PASS!");
        $finish;
    end
endmodule
