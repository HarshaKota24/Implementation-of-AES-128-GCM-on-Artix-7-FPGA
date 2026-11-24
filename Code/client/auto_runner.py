"""
Automated Hardware Runner for Nexys A7-100T AES-128-GCM Accelerator.
Continuously watches for board connection, flashes the FPGA bitstream via Vivado JTAG,
and runs live verification and benchmarking.
"""

import os
import sys
import time
import subprocess
from serial.tools import list_ports

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
VIVADO_BIN_DIR = r"E:\Vivado\2026.1\Vivado\bin"
BITSTREAM_PATH = os.path.join(PROJECT_ROOT, "vivado_proj", "aes_gcm.runs", "impl_1", "aes_gcm_uart_top.bit")
PROGRAM_TCL = os.path.join(PROJECT_ROOT, "scripts", "program_fpga.tcl")

# Add client folder to path to import AESGCM_FPGA
sys.path.insert(0, SCRIPT_DIR)
from aes_gcm_client import find_nexys_port, AESGCM_FPGA, run_self_test, run_benchmark


def print_banner():
    print(r"""
======================================================================
       __   ___  ____       ____  ____ __  __   ___  ____   ____    _    
      / _\ / _ \/ ___|     / ___|/ ___|  \/  | / _ \|  _ \ / ___|  / \   
     / /_\\  __/\___ \____| |  _| |   | |\/| || | | | |_) | |  _  / _ \  
    / ___ \\___ \___) |___| |_| | |___| |  | || |_| |  __/| |_| |/ ___ \ 
    \/   \/\____/____/     \____|\____|_|  |_(_)___/|_|    \____/_/   \_|
                DIGILENT NEXYS A7-100T AUTO-DEPLOYMENT RUNNER
======================================================================
""")


def wait_for_nexys_board():
    print("[*] Waiting for Digilent Nexys A7-100T connection via USB...")
    print("    (Plug in the micro-USB cable to PROG/UART and flip the POWER switch ON)")
    
    spinner = ["|", "/", "-", "\\"]
    idx = 0
    while True:
        port = find_nexys_port()
        if port:
            print(f"\n[+] Board detected on serial port: {port}")
            return port
        sys.stdout.write(f"\r    Searching for USB-UART interface... {spinner[idx % 4]}")
        sys.stdout.flush()
        idx += 1
        time.sleep(1.0)


def program_fpga():
    print("\n[*] Programming Artix-7 FPGA via Vivado Hardware Manager...")
    if not os.path.exists(BITSTREAM_PATH):
        print(f"[-] Error: Bitstream not found at {BITSTREAM_PATH}")
        return False

    vivado_exe = os.path.join(VIVADO_BIN_DIR, "vivado.bat")
    if not os.path.exists(vivado_exe):
        vivado_exe = "vivado"

    cmd = [
        vivado_exe,
        "-mode", "batch",
        "-source", PROGRAM_TCL,
        "-notrace"
    ]

    print(f"    Executing: {' '.join(cmd)}")
    env = os.environ.copy()
    env["Path"] = VIVADO_BIN_DIR + ";" + env.get("Path", "")

    proc = subprocess.run(cmd, cwd=PROJECT_ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if "Programmed device" in proc.stdout or proc.returncode == 0:
        print("[+] Bitstream loaded successfully! FPGA configured.")
        return True
    else:
        print("[-] Vivado programming log:")
        print(proc.stdout)
        return False


def interactive_session(fpga: AESGCM_FPGA):
    print("\n" + "=" * 60)
    print("Interactive AES-GCM Console (Type 'exit' to quit)")
    print("=" * 60)
    import secrets
    while True:
        try:
            line = input("\n[AES-GCM-Console] Enter plaintext string (or 'exit'): ").strip()
            if not line or line.lower() == "exit":
                break
            
            aad_str = input("[AES-GCM-Console] Enter AAD header (leave empty for none): ").strip()
            
            k = secrets.token_bytes(16)
            iv = secrets.token_bytes(12)
            pt = line.encode("utf-8")
            aad = aad_str.encode("utf-8")

            ct, tag = fpga.encrypt(k, iv, aad, pt)
            print("\n  >> FPGA Hardware Encryption:")
            print(f"     Key  (Hex): {k.hex()}")
            print(f"     IV   (Hex): {iv.hex()}")
            print(f"     CT   (Hex): {ct.hex()}")
            print(f"     Tag  (Hex): {tag.hex()}")

            # Immediate decryption verification
            rec_pt, tag_ok = fpga.decrypt(k, iv, aad, ct, tag)
            print(f"  >> Decrypt Tag Verification: {'PASS (tag_ok=1)' if tag_ok else 'FAIL'}")
            print(f"     Recovered Text          : {rec_pt.decode('utf-8', errors='replace')}")

        except KeyboardInterrupt:
            print("\nExiting interactive mode...")
            break
        except Exception as e:
            print(f"[-] Error: {e}")


def main():
    print_banner()
    port = wait_for_nexys_board()
    
    # Prompt user whether to program bitstream
    ans = input("\nProgram bitstream to Nexys A7 FPGA now? (Y/n): ").strip().lower()
    if ans in ("", "y", "yes"):
        success = program_fpga()
        if not success:
            print("[-] FPGA programming failed. You can retry or proceed if already flashed.")
            cont = input("Proceed to UART communication anyway? (y/N): ").strip().lower()
            if cont not in ("y", "yes"):
                return
    
    # Give FPGA reset/startup time
    time.sleep(0.5)

    print(f"\n[*] Opening serial connection on {port} @ 115200 baud...")
    try:
        fpga = AESGCM_FPGA(port, baud=115200, timeout=2.0)
    except Exception as e:
        print(f"[-] Failed to open serial port: {e}")
        return

    try:
        run_self_test(fpga)
        run_benchmark(fpga, iterations=10)
        interactive_session(fpga)
    finally:
        fpga.close()
        print("\nSession closed.")


if __name__ == "__main__":
    main()
