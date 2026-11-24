// AES-128 key expansion. Produces 11 round keys (rk0 = cipher key).
module aes128_key_expand (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire [127:0] key,
    output reg          done,
    output wire [1407:0] round_keys
);
    reg [127:0] rk [0:10];
    reg [127:0] w;
    reg [3:0]   round;
    reg         busy;

    wire [7:0] rcon;
    wire [31:0] rotw;
    wire [31:0] subw;
    wire [7:0]  sb0, sb1, sb2, sb3;
    wire [127:0] next_w;

    assign rotw = {w[23:0], w[31:24]};

    aes_sbox u_sb0 (.din(rotw[31:24]), .dout(sb0));
    aes_sbox u_sb1 (.din(rotw[23:16]), .dout(sb1));
    aes_sbox u_sb2 (.din(rotw[15:8]),  .dout(sb2));
    aes_sbox u_sb3 (.din(rotw[7:0]),   .dout(sb3));

    assign subw = {sb0, sb1, sb2, sb3};

    assign rcon =
        (round == 4'd1) ? 8'h01 :
        (round == 4'd2) ? 8'h02 :
        (round == 4'd3) ? 8'h04 :
        (round == 4'd4) ? 8'h08 :
        (round == 4'd5) ? 8'h10 :
        (round == 4'd6) ? 8'h20 :
        (round == 4'd7) ? 8'h40 :
        (round == 4'd8) ? 8'h80 :
        (round == 4'd9) ? 8'h1b :
                          8'h36;

    wire [31:0] t  = subw ^ {rcon, 24'b0};
    wire [31:0] w0 = w[127:96] ^ t;
    wire [31:0] w1 = w[95:64]  ^ w0;
    wire [31:0] w2 = w[63:32]  ^ w1;
    wire [31:0] w3 = w[31:0]   ^ w2;
    assign next_w = {w0, w1, w2, w3};

    genvar gi;
    generate
        for (gi = 0; gi < 11; gi = gi + 1) begin : g_rk
            assign round_keys[(11-gi)*128-1 -: 128] = rk[gi];
        end
    endgenerate

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy  <= 1'b0;
            done  <= 1'b0;
            round <= 4'd0;
            w     <= 128'b0;
            for (i = 0; i < 11; i = i + 1)
                rk[i] <= 128'b0;
        end else begin
            done <= 1'b0;
            if (start) begin
                rk[0] <= key;
                w     <= key;
                round <= 4'd1;
                busy  <= 1'b1;
            end else if (busy) begin
                rk[round] <= next_w;
                w         <= next_w;
                if (round == 4'd10) begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    round <= 4'd0;
                end else begin
                    round <= round + 4'd1;
                end
            end
        end
    end
endmodule
