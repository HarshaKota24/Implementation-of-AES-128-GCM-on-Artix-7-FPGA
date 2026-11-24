// GF(2^128) multiply for GHASH (NIST SP 800-38D Algorithm 1).
// Verilog din[127] is the leftmost bit of the block (coefficient of x^127).
module gf128_mul (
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
    reg [6:0]   cnt;
    reg         busy;

    wire [127:0] v_next = v[0] ? ({1'b0, v[127:1]} ^ R) : {1'b0, v[127:1]};
    wire [127:0] acc_next = x_reg[127] ? (acc ^ v) : acc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v     <= 128'b0;
            acc   <= 128'b0;
            x_reg <= 128'b0;
            cnt   <= 7'd0;
            busy  <= 1'b0;
            done  <= 1'b0;
            z     <= 128'b0;
        end else begin
            done <= 1'b0;
            if (start && !busy) begin
                v     <= h;
                acc   <= 128'b0;
                x_reg <= x;
                cnt   <= 7'd0;
                busy  <= 1'b1;
            end else if (busy) begin
                if (cnt == 7'd127) begin
                    z    <= acc_next;
                    done <= 1'b1;
                    busy <= 1'b0;
                end else begin
                    acc   <= acc_next;
                    v     <= v_next;
                    x_reg <= {x_reg[126:0], 1'b0};
                    cnt   <= cnt + 7'd1;
                end
            end
        end
    end
endmodule
