"""
AES-128-GCM Host Python Client for Digilent Nexys A7-100T.
Communicates via USB-UART bridge (115200 baud).
Verifies FPGA hardware results against standard Python cryptography library.
"""

import sys
import time
import struct
import os

try:
    import serial
    from serial.tools import list_ports
except ImportError:
    print("Error: 'pyserial' is not installed. Please run: pip install pyserial")
    sys.exit(1)

try:
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
except ImportError:
    print("Error: 'cryptography' is not installed. Please run: pip install cryptography")
    sys.exit(1)


SYNC_HDR = b"\x55\xAA"
CMD_ENC  = 0x01
CMD_DEC  = 0x02


def find_nexys_port():
    """Auto-detects FTDI USB serial port for Nexys A7."""
    ports = list_ports.comports()
    for p in ports:
        desc = p.description or ""
        mfg = getattr(p, "manufacturer", "") or ""
        if "USB Serial Port" in desc or "FTDI" in mfg or "Digilent" in desc or "Digilent" in mfg:
            return p.device
    return None


class AESGCM_FPGA:
    def __init__(self, port, baud=115200, timeout=2.0):
        self.ser = serial.Serial(port, baudrate=baud, timeout=timeout)
        time.sleep(0.1)
        self.ser.reset_input_buffer()
        self.ser.reset_output_buffer()

    def close(self):
        self.ser.close()

    def encrypt(self, key: bytes, iv: bytes, aad: bytes, plaintext: bytes):
        """Sends encryption request to FPGA and receives (ciphertext, tag)."""
        assert len(key) == 16, "Key must be 16 bytes (128-bit)"
        assert len(iv) == 12, "IV must be 12 bytes (96-bit)"
        assert len(plaintext) <= 256, "Hardware buffer supports payloads up to 256 bytes per transaction"

        # Frame: [0x55 0xAA] [CMD=1] [KEY: 16B] [IV: 12B] [AAD_LEN: 2B] [DATA_LEN: 4B] [AAD...] [PT...]
        frame = bytearray(SYNC_HDR)
        frame.append(CMD_ENC)
        frame.extend(key)
        frame.extend(iv)
        frame.extend(struct.pack(">H", len(aad)))
        frame.extend(struct.pack(">I", len(plaintext)))
        frame.extend(aad)
        frame.extend(plaintext)

        self.ser.write(frame)

        # Response: [0x55 0xAA] [STATUS: 1B] [TAG: 16B] [CIPHERTEXT...]
        hdr = self.ser.read(3)
        if len(hdr) < 3 or hdr[:2] != SYNC_HDR:
            raise RuntimeError(f"FPGA synchronization error or timeout: got {hdr.hex()}")

        status = hdr[2]
        tag = self.ser.read(16)
        if len(tag) < 16:
            raise RuntimeError("Timeout reading tag from FPGA")

        ciphertext = self.ser.read(len(plaintext))
        if len(ciphertext) < len(plaintext):
            raise RuntimeError(f"Timeout reading ciphertext from FPGA (got {len(ciphertext)} of {len(plaintext)})")

        return bytes(ciphertext), bytes(tag)

    def decrypt(self, key: bytes, iv: bytes, aad: bytes, ciphertext: bytes, expected_tag: bytes):
        """Sends decryption request to FPGA and receives (plaintext, tag_ok)."""
        assert len(key) == 16
        assert len(iv) == 12
        assert len(expected_tag) == 16
        assert len(ciphertext) <= 256, "Hardware buffer supports payloads up to 256 bytes per transaction"

        frame = bytearray(SYNC_HDR)
        frame.append(CMD_DEC)
        frame.extend(key)
        frame.extend(iv)
        frame.extend(struct.pack(">H", len(aad)))
        frame.extend(struct.pack(">I", len(ciphertext)))
        frame.extend(expected_tag)
        frame.extend(aad)
        frame.extend(ciphertext)

        self.ser.write(frame)

        hdr = self.ser.read(3)
        if len(hdr) < 3 or hdr[:2] != SYNC_HDR:
            raise RuntimeError(f"FPGA synchronization error or timeout: got {hdr.hex()}")

        status = hdr[2]
        tag_ok = (status == 0x00)
        tag = self.ser.read(16)
        plaintext = self.ser.read(len(ciphertext))

        return bytes(plaintext), tag_ok


def run_self_test(fpga: AESGCM_FPGA):
    print("=" * 60)
    print("Running Live FPGA Cryptographic Validation Suite")
    print("=" * 60)

    # Test 1: NIST SP 800-38D Test Case 2 (16-byte PT, no AAD)
    print("\n[Test 1] NIST Test Case 2 (16-byte Payload):")
    k = bytes.fromhex("00000000000000000000000000000000")
    iv = bytes.fromhex("000000000000000000000000")
    pt = bytes.fromhex("00000000000000000000000000000000")
    aad = b""

    ct_fpga, tag_fpga = fpga.encrypt(k, iv, aad, pt)
    print(f"  FPGA CT : {ct_fpga.hex()}")
    print(f"  FPGA Tag: {tag_fpga.hex()}")

    # Python ground truth
    aesgcm = AESGCM(k)
    expected = aesgcm.encrypt(iv, pt, aad)
    exp_ct = expected[:-16]
    exp_tag = expected[-16:]

    assert ct_fpga == exp_ct, "Ciphertext mismatch on Test 1!"
    assert tag_fpga == exp_tag, "Tag mismatch on Test 1!"
    print("  --> PASS: FPGA Output matches NIST standard and Python AESGCM.")

    # Test 2: Random Payload with Non-16-Byte AAD and Data
    print("\n[Test 2] Arbitrary Length Dynamic Encryption & Decryption:")
    k_rand = os.urandom(16)
    iv_rand = os.urandom(12)
    aad_rand = b"Security Header: Sender=FPGA, Recv=Host"
    pt_rand = b"The quick brown fox jumps over the lazy dog! Dynamic AES-128-GCM on Artix-7."

    print(f"  Plaintext ({len(pt_rand)} bytes): {pt_rand}")
    ct_fpga2, tag_fpga2 = fpga.encrypt(k_rand, iv_rand, aad_rand, pt_rand)
    print(f"  FPGA CT : {ct_fpga2.hex()[:32]}... [len={len(ct_fpga2)}]")
    print(f"  FPGA Tag: {tag_fpga2.hex()}")

    # Decrypt on FPGA
    dec_pt, tag_valid = fpga.decrypt(k_rand, iv_rand, aad_rand, ct_fpga2, tag_fpga2)
    assert tag_valid, "Tag validation failed on FPGA decryption!"
    assert dec_pt == pt_rand, "Plaintext corrupted on FPGA decryption!"
    print("  --> PASS: Full round-trip dynamic Encrypt & Decrypt successful.")

    # Test 3: Tamper Detection (Authentication Integrity)
    print("\n[Test 3] Tamper Detection & Authentication Rejection:")
    tampered_tag = bytearray(tag_fpga2)
    tampered_tag[0] ^= 0x01 # Flip 1 bit in tag

    _, tag_valid_tampered = fpga.decrypt(k_rand, iv_rand, aad_rand, ct_fpga2, bytes(tampered_tag))
    assert not tag_valid_tampered, "FPGA accepted a forged/tampered tag!"
    print("  --> PASS: FPGA successfully detected forged tag and rejected payload.")

    print("\n" + "=" * 60)
    print("ALL TESTS PASSED: FPGA Hardware Acceleration is 100% Operational!")
    print("=" * 60)


def run_benchmark(fpga: AESGCM_FPGA, iterations: int = 20):
    print("=" * 60)
    print("FPGA AES-128-GCM Hardware Throughput Benchmark")
    print("=" * 60)
    sizes = [16, 32, 64, 128, 256]
    key = os.urandom(16)
    iv = os.urandom(12)
    aad = b"BenchAAD16Bytes!"

    print(f"{'Payload Size (B)':<18} | {'Total Time (ms)':<16} | {'Effective Rate (KB/s)':<22}")
    print("-" * 62)
    for sz in sizes:
        pt = os.urandom(sz)
        start_t = time.perf_counter()
        for _ in range(iterations):
            ct, tag = fpga.encrypt(key, iv, aad, pt)
        elapsed = (time.perf_counter() - start_t) / iterations
        rate_kb = (sz / elapsed) / 1024.0
        print(f"{sz:<18} | {elapsed*1000:<16.2f} | {rate_kb:<22.2f}")
    print("=" * 62)


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(
        description="AES-128-GCM Host Hardware Accelerator Client for Artix-7 Nexys A7."
    )
    parser.add_argument("--port", "-p", default=None, help="Serial port (e.g. COM7). Auto-detected if omitted.")
    parser.add_argument("--baud", "-b", type=int, default=115200, help="Baud rate (default: 115200).")

    subparsers = parser.add_subparsers(dest="cmd")

    # test subcommand
    subparsers.add_parser("test", help="Run automated NIST and live hardware validation suite (default).")

    # benchmark subcommand
    p_bench = subparsers.add_parser("bench", help="Run throughput benchmark across payload sizes.")
    p_bench.add_argument("--iter", type=int, default=20, help="Iterations per block size (default: 20).")

    # interactive subcommand
    subparsers.add_parser("interactive", help="Start interactive live encryption/decryption terminal.")

    # encrypt subcommand
    p_enc = subparsers.add_parser("encrypt", help="Encrypt arbitrary text or hex.")
    p_enc.add_argument("plaintext", help="Plaintext string or hex (use --hex).")
    p_enc.add_argument("--key", "-k", default=None, help="128-bit key in 32 hex chars (random if omitted).")
    p_enc.add_argument("--iv", default=None, help="96-bit IV in 24 hex chars (random if omitted).")
    p_enc.add_argument("--aad", default="", help="Optional AAD string.")
    p_enc.add_argument("--hex", action="store_true", help="Treat plaintext as hex.")

    # decrypt subcommand
    p_dec = subparsers.add_parser("decrypt", help="Decrypt ciphertext and verify authentication tag.")
    p_dec.add_argument("ciphertext", help="Ciphertext in hex.")
    p_dec.add_argument("--tag", "-t", required=True, help="128-bit authentication tag in 32 hex chars.")
    p_dec.add_argument("--key", "-k", required=True, help="128-bit key in 32 hex chars.")
    p_dec.add_argument("--iv", required=True, help="96-bit IV in 24 hex chars.")
    p_dec.add_argument("--aad", default="", help="Optional AAD string.")

    args = parser.parse_args()

    port_name = args.port or find_nexys_port()
    if not port_name:
        print("[-] Error: Digilent/FTDI USB Serial Port not automatically detected.")
        print("    Available ports on this system:")
        all_ports = list_ports.comports()
        if not all_ports:
            print("      (No COM ports found. Connect the Nexys A7 USB cable and turn on power.)")
        else:
            for p in all_ports:
                print(f"      - {p.device}: {p.description}")
        print("\n    If your board is assigned one of the above, run explicitly:")
        print("      python aes_gcm_client.py --port <COM_PORT>")
        sys.exit(1)

    print(f"Connecting to FPGA on {port_name} @ {args.baud} baud...")
    client = AESGCM_FPGA(port_name, baud=args.baud)
    try:
        if args.cmd == "bench":
            run_benchmark(client, iterations=args.iter)
        elif args.cmd == "interactive":
            from auto_runner import interactive_session
            interactive_session(client)
        elif args.cmd == "encrypt":
            pt = bytes.fromhex(args.plaintext) if args.hex else args.plaintext.encode("utf-8")
            k = bytes.fromhex(args.key) if args.key else os.urandom(16)
            iv = bytes.fromhex(args.iv) if args.iv else os.urandom(12)
            aad = args.aad.encode("utf-8")

            ct, tag = client.encrypt(k, iv, aad, pt)
            print("=== Hardware Encryption Result ===")
            print(f"Key (Hex)       : {k.hex()}")
            print(f"IV (Hex)        : {iv.hex()}")
            print(f"AAD             : {args.aad}")
            print(f"Ciphertext (Hex): {ct.hex()}")
            print(f"Tag (Hex)       : {tag.hex()}")
        elif args.cmd == "decrypt":
            ct = bytes.fromhex(args.ciphertext)
            tag = bytes.fromhex(args.tag)
            k = bytes.fromhex(args.key)
            iv = bytes.fromhex(args.iv)
            aad = args.aad.encode("utf-8")

            pt, tag_ok = client.decrypt(k, iv, aad, ct, tag)
            print("=== Hardware Decryption Result ===")
            print(f"Authentication Tag: {'VALID (tag_ok == 1)' if tag_ok else 'FORGERY DETECTED (tag_ok == 0)'}")
            if tag_ok:
                try:
                    print(f"Plaintext (ASCII) : {pt.decode('utf-8')}")
                except UnicodeDecodeError:
                    print(f"Plaintext (Hex)   : {pt.hex()}")
        else:
            run_self_test(client)
    finally:
        client.close()
