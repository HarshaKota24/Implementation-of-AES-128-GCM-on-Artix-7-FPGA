// AES MixColumns on a 128-bit state (column-major, FIPS-197).
module aes_mixcolumns (
    input  wire [127:0] din,
    output wire [127:0] dout
);
    function [7:0] xtime;
        input [7:0] b;
        begin
            xtime = {b[6:0], 1'b0} ^ (8'h1b & {8{b[7]}});
        end
    endfunction

    function [31:0] mix_column;
        input [31:0] c;
        reg [7:0] a0, a1, a2, a3;
        begin
            a0 = c[31:24];
            a1 = c[23:16];
            a2 = c[15:8];
            a3 = c[7:0];
            mix_column = {
                xtime(a0) ^ (xtime(a1) ^ a1) ^ a2 ^ a3,
                a0 ^ xtime(a1) ^ (xtime(a2) ^ a2) ^ a3,
                a0 ^ a1 ^ xtime(a2) ^ (xtime(a3) ^ a3),
                (xtime(a0) ^ a0) ^ a1 ^ a2 ^ xtime(a3)
            };
        end
    endfunction

    assign dout = {
        mix_column(din[127:96]),
        mix_column(din[95:64]),
        mix_column(din[63:32]),
        mix_column(din[31:0])
    };
endmodule
