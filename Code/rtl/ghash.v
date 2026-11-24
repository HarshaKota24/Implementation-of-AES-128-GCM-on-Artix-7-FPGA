// GHASH: Y <- (Y XOR X) * H. Clear Y, load H, then feed 128-bit blocks.
// Parameter FAST_MUL = 1 selects 8-bit digit-serial multiplier (16 cycles vs 128 cycles).

`timescale 1ns / 1ps

module ghash #(
    parameter FAST_MUL = 1
) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         clear,
    input  wire         h_load,
    input  wire [127:0] h_in,
    input  wire         start,
    input  wire [127:0] x_in,
    output wire         done,
    output wire [127:0] y_out
);
    reg  [127:0] h;
    reg  [127:0] y;
    wire [127:0] prod;
    wire         mul_done;

    generate
        if (FAST_MUL) begin : gen_fast_mul
            gf128_mul_8bit u_mul (
                .clk  (clk),
                .rst_n(rst_n),
                .start(start),
                .x    (y ^ x_in),
                .h    (h),
                .done (mul_done),
                .z    (prod)
            );
        end else begin : gen_serial_mul
            gf128_mul u_mul (
                .clk  (clk),
                .rst_n(rst_n),
                .start(start),
                .x    (y ^ x_in),
                .h    (h),
                .done (mul_done),
                .z    (prod)
            );
        end
    endgenerate

    assign done  = mul_done;
    assign y_out = y;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            h <= 128'b0;
            y <= 128'b0;
        end else begin
            if (clear)
                y <= 128'b0;
            if (h_load)
                h <= h_in;
            if (mul_done)
                y <= prod;
        end
    end
endmodule
