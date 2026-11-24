// Iterative AES-128: one round per clock (~11 cycles / block).
module aes128_core (
    input  wire          clk,
    input  wire          rst_n,
    input  wire          start,
    input  wire [127:0]  din,
    input  wire [1407:0] round_keys,
    output reg           done,
    output reg  [127:0]  dout
);
    reg [127:0] state;
    reg [3:0]   round;
    reg         busy;

    wire [127:0] rk [0:10];
    genvar gi;
    generate
        for (gi = 0; gi < 11; gi = gi + 1) begin : g_rk
            assign rk[gi] = round_keys[(11-gi)*128-1 -: 128];
        end
    endgenerate

    wire [7:0] sb_in  [0:15];
    wire [7:0] sb_out [0:15];
    genvar bj;
    generate
        for (bj = 0; bj < 16; bj = bj + 1) begin : g_sbox
            assign sb_in[bj] = state[127-8*bj -: 8];
            aes_sbox u_sb (.din(sb_in[bj]), .dout(sb_out[bj]));
        end
    endgenerate

    wire [127:0] sub_state;
    generate
        for (bj = 0; bj < 16; bj = bj + 1) begin : g_pack
            assign sub_state[127-8*bj -: 8] = sb_out[bj];
        end
    endgenerate

    // ShiftRows on the SubBytes result (column-major layout).
    wire [127:0] shift_state;
    assign shift_state = {
        sub_state[127:120], sub_state[87:80],  sub_state[47:40],  sub_state[7:0],
        sub_state[95:88],   sub_state[55:48],  sub_state[15:8],   sub_state[103:96],
        sub_state[63:56],   sub_state[23:16],  sub_state[111:104],sub_state[71:64],
        sub_state[31:24],   sub_state[119:112],sub_state[79:72],  sub_state[39:32]
    };

    wire [127:0] mix_state;
    aes_mixcolumns u_mix (
        .din (shift_state),
        .dout(mix_state)
    );

    wire [127:0] round_in = (round == 4'd10) ? shift_state : mix_state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 128'b0;
            dout  <= 128'b0;
            round <= 4'd0;
            busy  <= 1'b0;
            done  <= 1'b0;
        end else begin
            done <= 1'b0;
            if (start) begin
                state <= din ^ rk[0];
                round <= 4'd1;
                busy  <= 1'b1;
            end else if (busy) begin
                state <= round_in ^ rk[round];
                if (round == 4'd10) begin
                    dout <= round_in ^ rk[round];
                    busy <= 1'b0;
                    done <= 1'b1;
                    round <= 4'd0;
                end else begin
                    round <= round + 4'd1;
                end
            end
        end
    end
endmodule
