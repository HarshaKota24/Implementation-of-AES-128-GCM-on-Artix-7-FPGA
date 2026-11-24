`timescale 1ns/1ps

// FIPS-197 AES-128 known-answer tests for the iterative cipher core.
module tb_aes128;
    reg          clk;
    reg          rst_n;
    reg          k_start;
    reg          a_start;
    reg  [127:0] key;
    reg  [127:0] din;
    wire         k_done;
    wire         a_done;
    wire [1407:0] round_keys;
    wire [127:0] dout;

    integer errors;

    aes128_key_expand u_kexp (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (k_start),
        .key        (key),
        .done       (k_done),
        .round_keys (round_keys)
    );

    aes128_core u_aes (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (a_start),
        .din        (din),
        .round_keys (round_keys),
        .done       (a_done),
        .dout       (dout)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task aes_encrypt;
        input  [127:0] t_key;
        input  [127:0] t_pt;
        input  [127:0] t_ct;
        input  [8*32:1] name;
        begin
            @(posedge clk);
            key     <= t_key;
            k_start <= 1'b1;
            @(posedge clk);
            k_start <= 1'b0;
            wait (k_done);
            @(posedge clk);
            din     <= t_pt;
            a_start <= 1'b1;
            @(posedge clk);
            a_start <= 1'b0;
            wait (a_done);
            @(posedge clk);
            if (dout !== t_ct) begin
                $display("FAIL %0s", name);
                $display("  got  %032h", dout);
                $display("  exp  %032h", t_ct);
                errors = errors + 1;
            end else begin
                $display("PASS %0s", name);
            end
        end
    endtask

    initial begin
        errors  = 0;
        rst_n   = 1'b0;
        k_start = 1'b0;
        a_start = 1'b0;
        key     = 128'b0;
        din     = 128'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        aes_encrypt(
            128'h000102030405060708090a0b0c0d0e0f,
            128'h00112233445566778899aabbccddeeff,
            128'h69c4e0d86a7b0430d8cdb78070b4c55a,
            "FIPS-197 appendix C.1"
        );

        aes_encrypt(
            128'h2b7e151628aed2a6abf7158809cf4f3c,
            128'h3243f6a8885a308d313198a2e0370734,
            128'h3925841d02dc09fbdc118597196a0b32,
            "FIPS-197 example"
        );

        if (errors == 0) begin
            $display("tb_aes128: ALL PASS");
            $finish;
        end else begin
            $display("tb_aes128: %0d FAIL", errors);
            $fatal(1);
        end
    end

    initial begin
        #200000;
        $display("tb_aes128: TIMEOUT");
        $fatal(1);
    end
endmodule
