#!/usr/bin/env python3
"""
Interactive CLI Client for Digilent Nexys A7 AES-128-GCM Hardware Accelerator.
Allows encrypting and decrypting with plain text strings directly from the terminal.
"""

import sys
import os
import struct
import time
import hashlib

try:
    import serial
    from serial.tools import list_ports
except ImportError:
    print("Error: 'pyserial' is not installed. Run: pip install pyserial")
    sys.exit(1)

try:
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
except ImportError:
    print("Error: 'cryptography' is not installed. Run: pip install cryptography")
    sys.exit(1)

SYNC_HDR = b"\x55\xAA"
CMD_ENC  = 0x01
CMD_DEC  = 0x02


def auto_detect_port():
    """Detect Nexys A7 FTDI COM Port."""
    ports = list_ports.comports()
    for p in ports:
        desc = p.description or ""
        mfg = getattr(p, "manufacturer", "") or ""
        hwid = getattr(p, "hwid", "") or ""
        if "USB Serial Port" in desc or "FTDI" in mfg or "0403:6010" in hwid or "Digilent" in desc:
            return p.device
    if ports:
        return ports[0].device
    return "COM8"


class AESGCM_FPGA:
    def __init__(self, port, baud=115200, timeout=2.0):
        self.ser = serial.Serial(port, baudrate=baud, timeout=timeout)
        time.sleep(0.15)
        self.ser.reset_input_buffer()
        self.ser.reset_output_buffer()

    def close(self):
        self.ser.close()

    def encrypt(self, key: bytes, iv: bytes, aad: bytes, plaintext: bytes):
        assert len(key) == 16, "Key must be exactly 16 bytes"
        assert len(iv) == 12, "IV must be exactly 12 bytes"
        assert len(plaintext) <= 256, "Max payload length is 256 bytes"

        frame = bytearray(SYNC_HDR)
        frame.append(CMD_ENC)
        frame.extend(key)
        frame.extend(iv)
        frame.extend(struct.pack(">H", len(aad)))
        frame.extend(struct.pack(">I", len(plaintext)))
        frame.extend(aad)
        frame.extend(plaintext)

        self.ser.write(frame)

        hdr = self.ser.read(3)
        if len(hdr) < 3 or hdr[:2] != SYNC_HDR:
            raise RuntimeError(f"FPGA sync error or timeout: got {hdr.hex() if hdr else 'empty'}")

        status = hdr[2]
        tag = self.ser.read(16)
        if len(tag) < 16:
            raise RuntimeError("Timeout reading authentication tag from FPGA")

        ciphertext = self.ser.read(len(plaintext))
        if len(ciphertext) < len(plaintext):
            raise RuntimeError(f"Timeout reading ciphertext from FPGA (got {len(ciphertext)} of {len(plaintext)} bytes)")

        return bytes(ciphertext), bytes(tag)

    def decrypt(self, key: bytes, iv: bytes, aad: bytes, ciphertext: bytes, expected_tag: bytes):
        assert len(key) == 16, "Key must be exactly 16 bytes"
        assert len(iv) == 12, "IV must be exactly 12 bytes"
        assert len(expected_tag) == 16, "Tag must be exactly 16 bytes"
        assert len(ciphertext) <= 256, "Max payload length is 256 bytes"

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
            raise RuntimeError(f"FPGA sync error or timeout: got {hdr.hex() if hdr else 'empty'}")

        status = hdr[2]
        tag_ok = (status == 0x00)
        tag = self.ser.read(16)
        plaintext = self.ser.read(len(ciphertext))

        return bytes(plaintext), tag_ok


def format_key(key_input: str) -> bytes:
    """
    Accepts:
    1. Hex string (32 hex characters = 16 bytes)
    2. Plaintext string:
       - If exactly 16 characters -> raw ASCII bytes
       - If shorter -> zero-padded to 16 bytes
       - If longer -> hashed via MD5 to 16 bytes
    """
    key_input = key_input.strip()
    if len(key_input) == 32:
        try:
            return bytes.fromhex(key_input)
        except ValueError:
            pass

    key_bytes = key_input.encode("utf-8")
    if len(key_bytes) == 16:
        return key_bytes
    elif len(key_bytes) < 16:
        return key_bytes.ljust(16, b"\x00")
    else:
        return hashlib.md5(key_bytes).digest()


def format_iv(iv_input: str) -> bytes:
    """Accepts 24 hex characters or string (padded/hashed to 12 bytes)."""
    iv_input = iv_input.strip()
    if not iv_input:
        return b"\x00" * 12

    if len(iv_input) == 24:
        try:
            return bytes.fromhex(iv_input)
        except ValueError:
            pass

    raw = iv_input.encode("utf-8")
    if len(raw) == 12:
        return raw
    elif len(raw) < 12:
        return raw.ljust(12, b"\x00")
    else:
        return hashlib.md5(raw).digest()[:12]


def interactive_encrypt(fpga: AESGCM_FPGA):
    print("\n--- [1] ENCRYPT PLAIN TEXT ---")
    key_str = input("Enter Key (plaintext string, e.g. 'my_secret_key' or 32-hex): ")
    if not key_str:
        key_str = "secret_key_1234"
        print(f"Using default key: '{key_str}'")

    key_bytes = format_key(key_str)

    iv_str = input("Enter IV (optional, press Enter for default 12 zeros or 24-hex): ")
    iv_bytes = format_iv(iv_str)

    pt_str = input("Enter Plaintext to encrypt: ")
    if not pt_str:
        print("[-] Plaintext cannot be empty.")
        return

    pt_bytes = pt_str.encode("utf-8")
    if len(pt_bytes) > 256:
        print(f"[-] Max length exceeded ({len(pt_bytes)} > 256 bytes). Please enter shorter text.")
        return

    aad_str = input("Enter Additional Authenticated Data (AAD) [optional, press Enter to skip]: ")
    aad_bytes = aad_str.encode("utf-8") if aad_str else b""

    print("\n[*] Sending request to FPGA...")
    ct_bytes, tag_bytes = fpga.encrypt(key_bytes, iv_bytes, aad_bytes, pt_bytes)

    # Cross-verify with Python
    ref = AESGCM(key_bytes)
    exp = ref.encrypt(iv_bytes, pt_bytes, aad_bytes)
    exp_ct = exp[:-16]
    exp_tag = exp[-16:]

    match = (ct_bytes == exp_ct and tag_bytes == exp_tag)

    print("\n" + "=" * 55)
    print(">>> FPGA HARDWARE ENCRYPTION RESULT <<<")
    print("=" * 55)
    print(f"Key (Hex)       : {key_bytes.hex()}")
    print(f"IV (Hex)        : {iv_bytes.hex()}")
    print(f"Ciphertext (Hex): {ct_bytes.hex()}")
    print(f"Auth Tag (Hex)  : {tag_bytes.hex()}")
    print(f"Verification    : {'MATCH (100% Correct vs Python AES-GCM)' if match else 'MISMATCH'}")
    print(f"Board Display   : 7-Segment shows 'AES-dOnE'  |  LED1 (Green) ON")
    print("=" * 55)
    print("Copy the Ciphertext & Auth Tag above to test decryption!\n")


def interactive_decrypt(fpga: AESGCM_FPGA):
    print("\n--- [2] DECRYPT CIPHER TEXT ---")
    key_str = input("Enter Key (same key used for encryption): ")
    if not key_str:
        key_str = "secret_key_1234"
        print(f"Using default key: '{key_str}'")

    key_bytes = format_key(key_str)

    iv_str = input("Enter IV (same IV used for encryption, press Enter if default): ")
    iv_bytes = format_iv(iv_str)

    ct_hex = input("Enter Ciphertext (in HEX): ").strip()
    try:
        ct_bytes = bytes.fromhex(ct_hex)
    except ValueError:
        print("[-] Invalid hex for ciphertext.")
        return

    tag_hex = input("Enter Auth Tag (in HEX, 32 hex chars): ").strip()
    try:
        tag_bytes = bytes.fromhex(tag_hex)
        if len(tag_bytes) != 16:
            print("[-] Auth tag must be exactly 16 bytes (32 hex characters).")
            return
    except ValueError:
        print("[-] Invalid hex for tag.")
        return

    aad_str = input("Enter AAD [optional, must match encryption AAD]: ")
    aad_bytes = aad_str.encode("utf-8") if aad_str else b""

    print("\n[*] Sending decryption request to FPGA...")
    pt_bytes, tag_ok = fpga.decrypt(key_bytes, iv_bytes, aad_bytes, ct_bytes, tag_bytes)

    print("\n" + "=" * 55)
    print(">>> FPGA HARDWARE DECRYPTION RESULT <<<")
    print("=" * 55)
    if tag_ok:
        try:
            pt_text = pt_bytes.decode("utf-8")
        except UnicodeDecodeError:
            pt_text = "<binary / non-utf8 data>"

        print(f"Status          : AUTHENTICATION PASSED (tag_ok = 1)")
        print(f"Board Display   : 7-Segment shows 'AES-PASS'  |  LED1 (Green) ON")
        print(f"Recovered Text  : {pt_text}")
        print(f"Recovered (Hex) : {pt_bytes.hex()}")
    else:
        print(f"Status          : AUTHENTICATION FAILED (tag_ok = 0)")
        print(f"Board Display   : 7-Segment shows 'AES-FAIL'  |  LED2 (Red) ON")
        print("Warning: Tag did not match! Data, key, or tag was modified.")
    print("=" * 55 + "\n")


def main():
    print("=" * 60)
    print("  Nexys A7 FPGA AES-128-GCM Interactive Console")
    print("=" * 60)

    port = auto_detect_port()
    print(f"[*] Detected Nexys A7 Serial Port: {port}")
    user_port = input(f"Press Enter to use [{port}] or type COM port: ").strip()
    if user_port:
        port = user_port

    try:
        fpga = AESGCM_FPGA(port)
        print(f"[+] Connected to FPGA on {port} @ 115200 baud\n")
    except Exception as e:
        print(f"[-] Failed to open serial port {port}: {e}")
        return

    try:
        while True:
            print("Select an option:")
            print("  1. Encrypt Plaintext")
            print("  2. Decrypt Ciphertext")
            print("  3. Exit")
            choice = input("Enter choice (1/2/3): ").strip()

            if choice == "1":
                interactive_encrypt(fpga)
            elif choice == "2":
                interactive_decrypt(fpga)
            elif choice == "3":
                print("Exiting...")
                break
            else:
                print("Invalid option. Enter 1, 2, or 3.\n")
    finally:
        fpga.close()


if __name__ == "__main__":
    main()
