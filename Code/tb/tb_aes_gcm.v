`timescale 1ns/1ps

// AES-128-GCM known-answer tests (McGrew/Viega / NIST SP 800-38D style).
module tb_aes_gcm;
    reg          clk;
    reg          rst_n;
    reg          start;
    reg          encrypt;
    reg  [127:0] key;
    reg  [95:0]  iv;
    reg  [127:0] tag_in;
    reg          aad_valid;
    reg          aad_last;
    reg  [127:0] aad_blk;
    reg  [4:0]   aad_nbytes;
    reg          data_valid;
    reg          data_last;
    reg  [127:0] data_blk;
    reg  [4:0]   data_nbytes;

    wire         aad_ready;
    wire         data_ready;
    wire         out_valid;
    wire [127:0] out_blk;
    wire         out_last;
    wire [4:0]   out_nbytes;
    wire [127:0] tag_out;
    wire         tag_ok;
    wire         done;
    wire         busy;

    integer errors;
    integer out_count;
    reg [127:0] captured [0:7];
    reg [4:0]   captured_n [0:7];

    aes_gcm dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (start),
        .encrypt     (encrypt),
        .key         (key),
        .iv          (iv),
        .tag_in      (tag_in),
        .aad_valid   (aad_valid),
        .aad_ready   (aad_ready),
        .aad_last    (aad_last),
        .aad_blk     (aad_blk),
        .aad_nbytes  (aad_nbytes),
        .data_valid  (data_valid),
        .data_ready  (data_ready),
        .data_last   (data_last),
        .data_blk    (data_blk),
        .data_nbytes (data_nbytes),
        .out_valid   (out_valid),
        .out_blk     (out_blk),
        .out_last    (out_last),
        .out_nbytes  (out_nbytes),
        .tag_out     (tag_out),
        .tag_ok      (tag_ok),
        .done        (done),
        .busy        (busy)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (out_valid) begin
            captured[out_count]   <= out_blk;
            captured_n[out_count] <= out_nbytes;
            out_count             <= out_count + 1;
        end
    end

    task send_aad;
        input [127:0] blk;
        input [4:0]   n;
        input         last;
        begin
            while (!aad_ready) @(posedge clk);
            aad_blk    <= blk;
            aad_nbytes <= n;
            aad_last   <= last;
            aad_valid  <= 1'b1;
            @(posedge clk);
            while (!(aad_valid && aad_ready)) @(posedge clk);
            aad_valid <= 1'b0;
            @(posedge clk);
        end
    endtask

    task send_data;
        input [127:0] blk;
        input [4:0]   n;
        input         last;
        begin
            while (!data_ready) @(posedge clk);
            data_blk    <= blk;
            data_nbytes <= n;
            data_last   <= last;
            data_valid  <= 1'b1;
            @(posedge clk);
            while (!(data_valid && data_ready)) @(posedge clk);
            data_valid <= 1'b0;
            @(posedge clk);
        end
    endtask

    task kickoff;
        input         t_enc;
        input [127:0] t_key;
        input [95:0]  t_iv;
        input [127:0] t_tag;
        begin
            out_count = 0;
            @(posedge clk);
            encrypt <= t_enc;
            key     <= t_key;
            iv      <= t_iv;
            tag_in  <= t_tag;
            start   <= 1'b1;
            @(posedge clk);
            start   <= 1'b0;
        end
    endtask

    task wait_done;
        begin
            wait (done);
            @(posedge clk);
        end
    endtask

    initial begin
        errors      = 0;
        out_count   = 0;
        rst_n       = 1'b0;
        start       = 1'b0;
        encrypt     = 1'b1;
        key         = 128'b0;
        iv          = 96'b0;
        tag_in      = 128'b0;
        aad_valid   = 1'b0;
        aad_last    = 1'b0;
        aad_blk     = 128'b0;
        aad_nbytes  = 5'd0;
        data_valid  = 1'b0;
        data_last   = 1'b0;
        data_blk    = 128'b0;
        data_nbytes = 5'd0;

        repeat (8) @(posedge clk);
        rst_n = 1'b1;
        repeat (4) @(posedge clk);

        // ---- Test Case 1: empty AAD, empty PT ----
        $display("=== GCM TC1 empty AAD/PT ===");
        kickoff(1'b1, 128'h0, 96'h0, 128'h58e2fccefa7e3061367f1d57a4e7455a);
        send_aad(128'h0, 5'd0, 1'b1);
        send_data(128'h0, 5'd0, 1'b1);
        wait_done();
        if (tag_out !== 128'h58e2fccefa7e3061367f1d57a4e7455a) begin
            $display("FAIL TC1 tag got %032h", tag_out);
            errors = errors + 1;
        end else if (out_count !== 0) begin
            $display("FAIL TC1 unexpected data out");
            errors = errors + 1;
        end else begin
            $display("PASS TC1");
        end

        // ---- Test Case 2: 16-byte PT, no AAD ----
        $display("=== GCM TC2 16-byte PT ===");
        kickoff(1'b1, 128'h0, 96'h0, 128'hab6e47d42cec13bdf53a67b21257bddf);
        send_aad(128'h0, 5'd0, 1'b1);
        send_data(128'h0, 5'd16, 1'b1);
        wait_done();
        if (tag_out !== 128'hab6e47d42cec13bdf53a67b21257bddf) begin
            $display("FAIL TC2 tag got %032h", tag_out);
            errors = errors + 1;
        end else if (captured[0] !== 128'h0388dace60b6a392f328c2b971b2fe78) begin
            $display("FAIL TC2 ct got %032h", captured[0]);
            errors = errors + 1;
        end else begin
            $display("PASS TC2 encrypt");
        end

        // Decrypt TC2 with good tag
        $display("=== GCM TC2 decrypt good tag ===");
        kickoff(1'b0, 128'h0, 96'h0, 128'hab6e47d42cec13bdf53a67b21257bddf);
        send_aad(128'h0, 5'd0, 1'b1);
        send_data(128'h0388dace60b6a392f328c2b971b2fe78, 5'd16, 1'b1);
        wait_done();
        if (!tag_ok) begin
            $display("FAIL TC2 decrypt tag_ok");
            errors = errors + 1;
        end else if (captured[0] !== 128'h0) begin
            $display("FAIL TC2 decrypt pt got %032h", captured[0]);
            errors = errors + 1;
        end else begin
            $display("PASS TC2 decrypt");
        end

        // Decrypt TC2 with bad tag
        $display("=== GCM TC2 decrypt bad tag ===");
        kickoff(1'b0, 128'h0, 96'h0, 128'hab6e47d42cec13bdf53a67b21257bdd0);
        send_aad(128'h0, 5'd0, 1'b1);
        send_data(128'h0388dace60b6a392f328c2b971b2fe78, 5'd16, 1'b1);
        wait_done();
        if (tag_ok) begin
            $display("FAIL TC2 bad tag was accepted");
            errors = errors + 1;
        end else begin
            $display("PASS TC2 bad tag rejected");
        end

        // ---- Test Case 4: AAD + partial last PT block (60 bytes) ----
        $display("=== GCM TC4 AAD + 60-byte PT ===");
        kickoff(
            1'b1,
            128'hfeffe9928665731c6d6a8f9467308308,
            96'hcafebabefacedbaddecaf888,
            128'h5bc94fbc3221a5db94fae95ae7121a47
        );
        send_aad(128'hfeedfacedeadbeeffeedfacedeadbeef, 5'd16, 1'b0);
        send_aad(128'habaddad2000000000000000000000000, 5'd4, 1'b1);
        send_data(128'hd9313225f88406e5a55909c5aff5269a, 5'd16, 1'b0);
        send_data(128'h86a7a9531534f7da2e4c303d8a318a72, 5'd16, 1'b0);
        send_data(128'h1c3c0c95956809532fcf0e2449a6b525, 5'd16, 1'b0);
        send_data(128'hb16aedf5aa0de657ba637b3900000000, 5'd12, 1'b1);
        wait_done();
        if (tag_out !== 128'h5bc94fbc3221a5db94fae95ae7121a47) begin
            $display("FAIL TC4 tag got %032h", tag_out);
            errors = errors + 1;
        end else if (captured[0] !== 128'h42831ec2217774244b7221b784d0d49c ||
                     captured[1] !== 128'he3aa212f2c02a4e035c17e2329aca12e ||
                     captured[2] !== 128'h21d514b25466931c7d8f6a5aac84aa05 ||
                     captured[3] !== 128'h1ba30b396a0aac973d58e09100000000) begin
            $display("FAIL TC4 ciphertext");
            $display("  blk0 %032h", captured[0]);
            $display("  blk1 %032h", captured[1]);
            $display("  blk2 %032h", captured[2]);
            $display("  blk3 %032h", captured[3]);
            errors = errors + 1;
        end else begin
            $display("PASS TC4 encrypt");
        end

        // Decrypt TC4
        $display("=== GCM TC4 decrypt ===");
        kickoff(
            1'b0,
            128'hfeffe9928665731c6d6a8f9467308308,
            96'hcafebabefacedbaddecaf888,
            128'h5bc94fbc3221a5db94fae95ae7121a47
        );
        send_aad(128'hfeedfacedeadbeeffeedfacedeadbeef, 5'd16, 1'b0);
        send_aad(128'habaddad2000000000000000000000000, 5'd4, 1'b1);
        send_data(128'h42831ec2217774244b7221b784d0d49c, 5'd16, 1'b0);
        send_data(128'he3aa212f2c02a4e035c17e2329aca12e, 5'd16, 1'b0);
        send_data(128'h21d514b25466931c7d8f6a5aac84aa05, 5'd16, 1'b0);
        send_data(128'h1ba30b396a0aac973d58e09100000000, 5'd12, 1'b1);
        wait_done();
        if (!tag_ok) begin
            $display("FAIL TC4 decrypt tag_ok");
            errors = errors + 1;
        end else if (captured[0] !== 128'hd9313225f88406e5a55909c5aff5269a ||
                     captured[1] !== 128'h86a7a9531534f7da2e4c303d8a318a72 ||
                     captured[2] !== 128'h1c3c0c95956809532fcf0e2449a6b525 ||
                     captured[3] !== 128'hb16aedf5aa0de657ba637b3900000000) begin
            $display("FAIL TC4 plaintext");
            errors = errors + 1;
        end else begin
            $display("PASS TC4 decrypt");
        end

        if (errors == 0) begin
            $display("tb_aes_gcm: ALL PASS");
            $finish;
        end else begin
            $display("tb_aes_gcm: %0d FAIL", errors);
            $fatal(1);
        end
    end

    initial begin
        #5_000_000;
        $display("tb_aes_gcm: TIMEOUT");
        $fatal(1);
    end
endmodule
