// AES-128-GCM (NIST SP 800-38D): 96-bit IV, 128-bit tag, encrypt and decrypt.
module aes_gcm (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire         encrypt,       // 1 = encrypt, 0 = decrypt
    input  wire [127:0] key,
    input  wire [95:0]  iv,
    input  wire [127:0] tag_in,        // expected tag (decrypt)

    input  wire         aad_valid,
    output reg          aad_ready,
    input  wire         aad_last,
    input  wire [127:0] aad_blk,
    input  wire [4:0]   aad_nbytes,    // 0..16; 0 with last = empty AAD

    input  wire         data_valid,
    output reg          data_ready,
    input  wire         data_last,
    input  wire [127:0] data_blk,
    input  wire [4:0]   data_nbytes,   // 0..16; 0 with last = empty PT/CT

    output reg          out_valid,
    output reg  [127:0] out_blk,
    output reg          out_last,
    output reg  [4:0]   out_nbytes,

    output reg  [127:0] tag_out,
    output reg          tag_ok,
    output reg          done,
    output wire         busy
);
    localparam [3:0]
        S_IDLE      = 4'd0,
        S_KEYEXP    = 4'd1,
        S_H         = 4'd2,
        S_H_WAIT    = 4'd3,
        S_J0        = 4'd4,
        S_J0_WAIT   = 4'd5,
        S_AAD       = 4'd6,
        S_AAD_GH    = 4'd7,
        S_DATA      = 4'd8,
        S_DATA_AES  = 4'd9,
        S_DATA_GH   = 4'd10,
        S_LEN       = 4'd11,
        S_LEN_GH    = 4'd12,
        S_TAG       = 4'd13,
        S_DONE      = 4'd14;

    function [127:0] pad_block;
        input [127:0] blk;
        input [4:0]   nbytes;
        integer       bi;
        begin
            pad_block = 128'b0;
            for (bi = 0; bi < 16; bi = bi + 1) begin
                if (bi < nbytes)
                    pad_block[127-8*bi -: 8] = blk[127-8*bi -: 8];
            end
        end
    endfunction

    function [127:0] inc32;
        input [127:0] c;
        begin
            inc32 = {c[127:32], c[31:0] + 32'd1};
        end
    endfunction

    reg  [3:0]   state;
    reg          enc_r;
    reg  [127:0] tag_in_r;
    reg  [95:0]  iv_r;
    reg  [127:0] j0;
    reg  [127:0] ctr;
    reg  [127:0] ekj0;
    reg  [63:0]  aad_bits;
    reg  [63:0]  data_bits;
    reg  [127:0] cap_blk;
    reg  [4:0]   cap_nbytes;
    reg          cap_last;

    wire         kexp_done;
    wire [1407:0] round_keys;
    reg          kexp_start;
    reg          aes_start;
    wire         aes_done;
    wire [127:0] aes_dout;
    reg  [127:0] aes_din;

    reg          gh_clear;
    reg          gh_h_load;
    reg          gh_start;
    wire         gh_done;
    wire [127:0] gh_y;
    reg  [127:0] gh_x;

    assign busy = (state != S_IDLE) && (state != S_DONE);

    aes128_key_expand u_kexp (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (kexp_start),
        .key        (key),
        .done       (kexp_done),
        .round_keys (round_keys)
    );

    aes128_core u_aes (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (aes_start),
        .din        (aes_din),
        .round_keys (round_keys),
        .done       (aes_done),
        .dout       (aes_dout)
    );

    ghash u_ghash (
        .clk    (clk),
        .rst_n  (rst_n),
        .clear  (gh_clear),
        .h_load (gh_h_load),
        .h_in   (aes_dout),
        .start  (gh_start),
        .x_in   (gh_x),
        .done   (gh_done),
        .y_out  (gh_y)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            enc_r      <= 1'b0;
            tag_in_r   <= 128'b0;
            iv_r       <= 96'b0;
            j0         <= 128'b0;
            ctr        <= 128'b0;
            ekj0       <= 128'b0;
            aad_bits   <= 64'b0;
            data_bits  <= 64'b0;
            cap_blk    <= 128'b0;
            cap_nbytes <= 5'd0;
            cap_last   <= 1'b0;
            kexp_start <= 1'b0;
            aes_start  <= 1'b0;
            aes_din    <= 128'b0;
            gh_clear   <= 1'b0;
            gh_h_load  <= 1'b0;
            gh_start   <= 1'b0;
            gh_x       <= 128'b0;
            aad_ready  <= 1'b0;
            data_ready <= 1'b0;
            out_valid  <= 1'b0;
            out_blk    <= 128'b0;
            out_last   <= 1'b0;
            out_nbytes <= 5'd0;
            tag_out    <= 128'b0;
            tag_ok     <= 1'b0;
            done       <= 1'b0;
        end else begin
            kexp_start <= 1'b0;
            aes_start  <= 1'b0;
            gh_clear   <= 1'b0;
            gh_h_load  <= 1'b0;
            gh_start   <= 1'b0;
            aad_ready  <= 1'b0;
            data_ready <= 1'b0;
            out_valid  <= 1'b0;

            case (state)
                S_IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        enc_r      <= encrypt;
                        tag_in_r   <= tag_in;
                        iv_r       <= iv;
                        aad_bits   <= 64'b0;
                        data_bits  <= 64'b0;
                        tag_ok     <= 1'b0;
                        kexp_start <= 1'b1;
                        gh_clear   <= 1'b1;
                        state      <= S_KEYEXP;
                    end
                end

                S_KEYEXP: begin
                    if (kexp_done) begin
                        aes_din   <= 128'b0;
                        aes_start <= 1'b1;
                        state     <= S_H_WAIT;
                    end
                end

                S_H_WAIT: begin
                    if (aes_done) begin
                        gh_h_load <= 1'b1;
                        j0        <= {iv_r, 32'h0000_0001};
                        aes_din   <= {iv_r, 32'h0000_0001};
                        aes_start <= 1'b1;
                        state     <= S_J0_WAIT;
                    end
                end

                S_J0_WAIT: begin
                    if (aes_done) begin
                        ekj0  <= aes_dout;
                        ctr   <= inc32({iv_r, 32'h0000_0001});
                        state <= S_AAD;
                    end
                end

                S_AAD: begin
                    aad_ready <= 1'b1;
                    if (aad_valid && aad_ready) begin
                        aad_ready <= 1'b0;
                        if (aad_nbytes == 5'd0) begin
                            state <= S_DATA;
                        end else begin
                            cap_last   <= aad_last;
                            aad_bits   <= aad_bits + {56'b0, aad_nbytes, 3'b0};
                            gh_x       <= pad_block(aad_blk, aad_nbytes);
                            gh_start   <= 1'b1;
                            state      <= S_AAD_GH;
                        end
                    end
                end

                S_AAD_GH: begin
                    if (gh_done) begin
                        if (cap_last)
                            state <= S_DATA;
                        else
                            state <= S_AAD;
                    end
                end

                S_DATA: begin
                    data_ready <= 1'b1;
                    if (data_valid && data_ready) begin
                        data_ready <= 1'b0;
                        cap_blk    <= data_blk;
                        cap_nbytes <= data_nbytes;
                        cap_last   <= data_last;
                        if (data_nbytes == 5'd0) begin
                            state <= S_LEN;
                        end else begin
                            aes_din   <= ctr;
                            aes_start <= 1'b1;
                            state     <= S_DATA_AES;
                        end
                    end
                end

                S_DATA_AES: begin
                    if (aes_done) begin
                        out_blk    <= pad_block(cap_blk ^ aes_dout, cap_nbytes);
                        out_nbytes <= cap_nbytes;
                        out_last   <= cap_last;
                        out_valid  <= 1'b1;
                        data_bits  <= data_bits + {56'b0, cap_nbytes, 3'b0};
                        gh_x       <= enc_r ? pad_block(cap_blk ^ aes_dout, cap_nbytes)
                                            : pad_block(cap_blk, cap_nbytes);
                        gh_start   <= 1'b1;
                        ctr        <= inc32(ctr);
                        state      <= S_DATA_GH;
                    end
                end

                S_DATA_GH: begin
                    if (gh_done) begin
                        if (cap_last)
                            state <= S_LEN;
                        else
                            state <= S_DATA;
                    end
                end

                S_LEN: begin
                    gh_x     <= {aad_bits, data_bits};
                    gh_start <= 1'b1;
                    state    <= S_LEN_GH;
                end

                S_LEN_GH: begin
                    if (gh_done)
                        state <= S_TAG;
                end

                S_TAG: begin
                    tag_out <= ekj0 ^ gh_y;
                    tag_ok  <= ((ekj0 ^ gh_y) == tag_in_r);
                    done    <= 1'b1;
                    state   <= S_DONE;
                end

                S_DONE: begin
                    done <= 1'b1;
                    if (start) begin
                        done       <= 1'b0;
                        enc_r      <= encrypt;
                        tag_in_r   <= tag_in;
                        iv_r       <= iv;
                        aad_bits   <= 64'b0;
                        data_bits  <= 64'b0;
                        tag_ok     <= 1'b0;
                        kexp_start <= 1'b1;
                        gh_clear   <= 1'b1;
                        state      <= S_KEYEXP;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
