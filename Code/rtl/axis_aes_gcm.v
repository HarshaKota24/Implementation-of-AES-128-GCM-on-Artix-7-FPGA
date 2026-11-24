// AXI4-Stream Wrapper for AES-128-GCM Cryptographic Engine.
// Designed for seamless integration into Xilinx Vivado IP Integrator,
// AXI DMA engines, and MicroBlaze / Zynq SoC pipelines.
//
// Slave AXI-Stream Protocol:
// - TUSER[1:0] flags packet type:
//     2'b00: Header / Control block: TDATA = {encrypt[0], rsvd[30:0], key[127:0]} (First beat: Key + mode)
//            Followed immediately by beat with TDATA = {tag_in[127:0], iv[95:0]} (Second beat: IV + optional Tag_in)
//     2'b01: Additional Authenticated Data (AAD) block
//     2'b10: Payload Data block (Plaintext for encrypt, Ciphertext for decrypt)
// - TKEEP[15:0]: Byte enable mask (supports arbitrary-length payload endings)
// - TLAST: Signals end of the current section/stream
//
// Master AXI-Stream Protocol:
// - TDATA[127:0]: Resulting ciphertext or recovered plaintext
// - TKEEP[15:0]: Output byte enable mask
// - TLAST: Signals end of output stream
// - TUSER[0]: Tag authentication flag (1 = Tag Valid, 0 = Tampered / Forged)

`timescale 1ns / 1ps

module axis_aes_gcm #(
    parameter FAST_MUL = 1
) (
    input  wire         aclk,
    input  wire         aresetn,

    // Slave AXI-Stream (Config & Inbound Data)
    input  wire [127:0] s_axis_tdata,
    input  wire [15:0]  s_axis_tkeep,
    input  wire [1:0]   s_axis_tuser,
    input  wire         s_axis_tlast,
    input  wire         s_axis_tvalid,
    output reg          s_axis_tready,

    // Master AXI-Stream (Outbound Data & Tag Status)
    output reg  [127:0] m_axis_tdata,
    output reg  [15:0]  m_axis_tkeep,
    output reg  [1:0]   m_axis_tuser,
    output reg          m_axis_tlast,
    output reg          m_axis_tvalid,
    input  wire         m_axis_tready
);

    // Internal registers for core control
    reg         core_start;
    reg         core_encrypt;
    reg [127:0] core_key;
    reg [95:0]  core_iv;
    reg [127:0] core_tag_in;

    reg         core_aad_valid;
    wire        core_aad_ready;
    reg         core_aad_last;
    reg [127:0] core_aad_blk;
    reg [4:0]   core_aad_nbytes;

    reg         core_data_valid;
    wire        core_data_ready;
    reg         core_data_last;
    reg [127:0] core_data_blk;
    reg [4:0]   core_data_nbytes;

    wire        core_out_valid;
    wire [127:0] core_out_blk;
    wire        core_out_last;
    wire [4:0]  core_out_nbytes;
    wire [127:0] core_tag_out;
    wire        core_tag_ok;
    wire        core_done;
    wire        core_busy;

    // Convert TKEEP to byte count
    function [4:0] keep_to_nbytes;
        input [15:0] k;
        integer i;
        reg [4:0] cnt;
        begin
            cnt = 5'd0;
            for (i = 0; i < 16; i = i + 1) begin
                if (k[i]) cnt = cnt + 5'd1;
            end
            keep_to_nbytes = cnt;
        end
    endfunction

    // Convert byte count to TKEEP mask
    function [15:0] nbytes_to_keep;
        input [4:0] n;
        integer i;
        reg [15:0] m;
        begin
            m = 16'h0000;
            for (i = 0; i < 16; i = i + 1) begin
                if (i < n) m[15 - i] = 1'b1;
            end
            nbytes_to_keep = m;
        end
    endfunction

    // Instantiate core AES-GCM engine
    aes_gcm u_aes_gcm (
        .clk        (aclk),
        .rst_n      (aresetn),
        .start      (core_start),
        .encrypt    (core_encrypt),
        .key        (core_key),
        .iv         (core_iv),
        .aad_valid  (core_aad_valid),
        .aad_ready  (core_aad_ready),
        .aad_last   (core_aad_last),
        .aad_blk    (core_aad_blk),
        .aad_nbytes (core_aad_nbytes),
        .data_valid (core_data_valid),
        .data_ready (core_data_ready),
        .data_last  (core_data_last),
        .data_blk   (core_data_blk),
        .data_nbytes(core_data_nbytes),
        .tag_in     (core_tag_in),
        .out_valid  (core_out_valid),
        .out_blk    (core_out_blk),
        .out_last   (core_out_last),
        .out_nbytes (core_out_nbytes),
        .tag_out    (core_tag_out),
        .tag_ok     (core_tag_ok),
        .done       (core_done),
        .busy       (core_busy)
    );

    // Stream Control FSM States
    localparam S_CFG_KEY = 4'd0;
    localparam S_CFG_IV  = 4'd1;
    localparam S_STREAM  = 4'd2;
    localparam S_OUT_TAG = 4'd3;

    reg [3:0] fsm_state;

    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            fsm_state       <= S_CFG_KEY;
            s_axis_tready   <= 1'b0;
            m_axis_tvalid   <= 1'b0;
            m_axis_tdata    <= 128'b0;
            m_axis_tkeep    <= 16'b0;
            m_axis_tuser    <= 2'b0;
            m_axis_tlast    <= 1'b0;
            core_start      <= 1'b0;
            core_encrypt    <= 1'b1;
            core_key        <= 128'b0;
            core_iv         <= 96'b0;
            core_tag_in     <= 128'b0;
            core_aad_valid  <= 1'b0;
            core_aad_blk    <= 128'b0;
            core_aad_last   <= 1'b0;
            core_aad_nbytes <= 5'd0;
            core_data_valid <= 1'b0;
            core_data_blk   <= 128'b0;
            core_data_last  <= 1'b0;
            core_data_nbytes<= 5'd0;
        end else begin
            core_start <= 1'b0;

            // Stream out payload data as soon as produced by core
            if (core_out_valid) begin
                m_axis_tvalid <= 1'b1;
                m_axis_tdata  <= core_out_blk;
                m_axis_tkeep  <= nbytes_to_keep(core_out_nbytes);
                m_axis_tuser  <= 2'b10;
                m_axis_tlast  <= 1'b0;
            end else if (m_axis_tvalid && m_axis_tready) begin
                m_axis_tvalid <= 1'b0;
            end

            case (fsm_state)
                // Beat 1: Latch 128-bit Key & Mode
                S_CFG_KEY: begin
                    s_axis_tready <= 1'b1;
                    if (s_axis_tvalid && s_axis_tready && (s_axis_tuser == 2'b00)) begin
                        core_key     <= s_axis_tdata;
                        core_encrypt <= s_axis_tkeep[0]; // Bit 0 selects encrypt (1) or decrypt (0)
                        fsm_state    <= S_CFG_IV;
                    end
                end

                // Beat 2: Latch 96-bit IV and optional 128-bit Tag (for decrypt)
                S_CFG_IV: begin
                    if (s_axis_tvalid && s_axis_tready && (s_axis_tuser == 2'b00)) begin
                        core_iv       <= s_axis_tdata[127:32]; // Top 96 bits = IV
                        core_tag_in   <= s_axis_tdata;        // For decrypt compare
                        core_start    <= 1'b1;                // Trigger core
                        s_axis_tready <= 1'b0;
                        fsm_state     <= S_STREAM;
                    end
                end

                // Stream AAD and Payload data blocks
                S_STREAM: begin
                    // Feed AAD blocks
                    if (s_axis_tuser == 2'b01) begin
                        s_axis_tready   <= core_aad_ready;
                        core_aad_valid  <= s_axis_tvalid && core_aad_ready;
                        core_aad_blk    <= s_axis_tdata;
                        core_aad_last   <= s_axis_tlast;
                        core_aad_nbytes <= (s_axis_tkeep == 16'h0000) ? 5'd0 : keep_to_nbytes(s_axis_tkeep);
                    end
                    // Feed Payload data blocks
                    else if (s_axis_tuser == 2'b10) begin
                        s_axis_tready    <= core_data_ready;
                        core_data_valid  <= s_axis_tvalid && core_data_ready;
                        core_data_blk    <= s_axis_tdata;
                        core_data_last   <= s_axis_tlast;
                        core_data_nbytes <= (s_axis_tkeep == 16'h0000) ? 5'd0 : keep_to_nbytes(s_axis_tkeep);
                    end else begin
                        s_axis_tready <= 1'b0;
                    end

                    // When core completes authentication tag generation
                    if (core_done) begin
                        fsm_state <= S_OUT_TAG;
                    end
                end

                // Final Beat: Stream out 128-bit Authentication Tag and tag_ok status
                S_OUT_TAG: begin
                    s_axis_tready <= 1'b0;
                    if (!m_axis_tvalid || m_axis_tready) begin
                        m_axis_tvalid   <= 1'b1;
                        m_axis_tdata    <= core_tag_out;
                        m_axis_tkeep    <= 16'hFFFF;
                        m_axis_tuser[0] <= core_tag_ok; // 1 = Valid Tag, 0 = Tampered
                        m_axis_tuser[1] <= 1'b1;        // Marks tag beat
                        m_axis_tlast    <= 1'b1;        // End of stream
                        fsm_state       <= S_CFG_KEY;   // Ready for next packet
                    end
                end
            endcase
        end
    end

endmodule
