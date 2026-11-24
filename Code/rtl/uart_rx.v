// UART Receiver (Default: 115200 baud @ 100 MHz clk)
module uart_rx #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD     = 115_200
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rxd,
    output reg        valid,
    output reg  [7:0] data
);
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD;
    localparam HALF_BIT     = CLKS_PER_BIT / 2;

    localparam [1:0]
        IDLE  = 2'd0,
        START = 2'd1,
        DATA  = 2'd2,
        STOP  = 2'd3;

    reg [1:0]  state;
    reg [15:0] clk_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  rx_byte;
    reg        rxd_sync1, rxd_sync;

    // Double flop synchronization for RX line
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rxd_sync1 <= 1'b1;
            rxd_sync  <= 1'b1;
        end else begin
            rxd_sync1 <= rxd;
            rxd_sync  <= rxd_sync1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= IDLE;
            clk_cnt <= 16'd0;
            bit_idx <= 3'd0;
            rx_byte <= 8'd0;
            valid   <= 1'b0;
            data    <= 8'd0;
        end else begin
            valid <= 1'b0;
            case (state)
                IDLE: begin
                    clk_cnt <= 16'd0;
                    bit_idx <= 3'd0;
                    if (!rxd_sync) // Start bit detected
                        state <= START;
                end

                START: begin
                    if (clk_cnt == HALF_BIT) begin
                        if (!rxd_sync) begin
                            clk_cnt <= 16'd0;
                            state   <= DATA;
                        end else begin
                            state   <= IDLE; // False start bit
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end

                DATA: begin
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt          <= 16'd0;
                        rx_byte[bit_idx] <= rxd_sync;
                        if (bit_idx == 3'd7) begin
                            state <= STOP;
                        end else begin
                            bit_idx <= bit_idx + 3'd1;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end

                STOP: begin
                    if (clk_cnt == CLKS_PER_BIT - 1) begin
                        clk_cnt <= 16'd0;
                        if (rxd_sync) begin // Valid stop bit
                            data  <= rx_byte;
                            valid <= 1'b1;
                        end
                        state <= IDLE;
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end
endmodule
