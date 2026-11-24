// High-Throughput 8-Bit Digit-Serial GF(2^128) Multiplier for GHASH.
// Computes Z = X * H in exactly 16 clock cycles (8 bits per clock cycle).
// NIST SP 800-38D Algorithm 1 compliant with reduction polynomial x^128 + x^7 + x^2 + x + 1.
// Drop-in compatible with standard gf128_mul port interface.

`timescale 1ns / 1ps

module gf128_mul_8bit (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire [127:0] x,
    input  wire [127:0] h,
    output reg          done,
    output reg  [127:0] z
);
    localparam [127:0] R = 128'hE100_0000_0000_0000_0000_0000_0000_0000;

    reg [127:0] v;
    reg [127:0] acc;
    reg [127:0] x_reg;
    reg [3:0]   cnt;
    reg         busy;

    // Single-bit Galois field reduction step
    function [127:0] step_v;
        input [127:0] in_v;
        begin
            step_v = in_v[0] ? ({1'b0, in_v[127:1]} ^ R) : {1'b0, in_v[127:1]};
        end
    endfunction

    // 8-step unrolled combinational cascade for the current 8-bit digit
    wire [127:0] v0 = v;
    wire [127:0] v1 = step_v(v0);
    wire [127:0] v2 = step_v(v1);
    wire [127:0] v3 = step_v(v2);
    wire [127:0] v4 = step_v(v3);
    wire [127:0] v5 = step_v(v4);
    wire [127:0] v6 = step_v(v5);
    wire [127:0] v7 = step_v(v6);
    wire [127:0] v_next = step_v(v7);

    wire [7:0] cur_byte = x_reg[127:120];

    // Accumulate the 8 bits simultaneously
    wire [127:0] acc_next = acc ^
        (cur_byte[7] ? v0 : 128'b0) ^
        (cur_byte[6] ? v1 : 128'b0) ^
        (cur_byte[5] ? v2 : 128'b0) ^
        (cur_byte[4] ? v3 : 128'b0) ^
        (cur_byte[3] ? v4 : 128'b0) ^
        (cur_byte[2] ? v5 : 128'b0) ^
        (cur_byte[1] ? v6 : 128'b0) ^
        (cur_byte[0] ? v7 : 128'b0);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v     <= 128'b0;
            acc   <= 128'b0;
            x_reg <= 128'b0;
            cnt   <= 4'd0;
            busy  <= 1'b0;
            done  <= 1'b0;
            z     <= 128'b0;
        end else begin
            done <= 1'b0;
            if (start && !busy) begin
                v     <= h;
                acc   <= 128'b0;
                x_reg <= x;
                cnt   <= 4'd0;
                busy  <= 1'b1;
            end else if (busy) begin
                if (cnt == 4'd15) begin
                    z    <= acc_next;
                    done <= 1'b1;
                    busy <= 1'b0;
                end else begin
                    acc   <= acc_next;
                    v     <= v_next;
                    x_reg <= {x_reg[119:0], 8'b0};
                    cnt   <= cnt + 4'd1;
                end
            end
        end
    end

endmodule
