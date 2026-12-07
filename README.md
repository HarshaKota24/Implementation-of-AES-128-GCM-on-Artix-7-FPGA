# Implementation of AES-128-GCM on Artix-7 FPGA

**B.Tech. Project (CSP-400A) | Department of Computer Science and Engineering | IIT Roorkee**

- **Authors**: Harshavardhan (`23114049`), Hanuma Nihar (`23114110`)
- **Supervisor**: Dr. Rajat Sadhukhan
- **Target Device**: AMD/Xilinx Artix-7 (`xc7a100tcsg324-1`) on **Digilent Nexys A7-100T**
- **Repository**: [HarshaKota24/Implementation-of-AES-128-GCM-on-Artix-7-FPGA](https://github.com/HarshaKota24/Implementation-of-AES-128-GCM-on-Artix-7-FPGA)

---

## Overview

This project implements a complete, synthesizable **AES-128-GCM** (Galois/Counter Mode) authenticated encryption and decryption accelerator in pure **Verilog-2001** (zero vendor IP cores, 0 Block RAMs, and 0 DSP slices).

It combines:
- An **iterative AES-128 cipher engine** and **10-cycle key schedule** compliant with **FIPS 197**.
- A **GHASH authentication engine** in $\mathrm{GF}(2^{128})$ using a **16-cycle 8-bit digit-serial multiplier** (`gf128_mul_8bit.v`, drop-in compatible with the 128-cycle serial reference `gf128_mul.v`) compliant with **NIST SP 800-38D** (96-bit IV, 128-bit authentication tag, partial tail blocks, and constant-time tag comparison).
- A **22-state USB-UART host protocol parser** (`115200 baud, 8N1`), onboard **status LEDs**, and a live **8-digit 7-segment display** (`AES-WAIT`, `AES-bUSY`, `AES-dOnE`, `AES-PASS`, `AES-FAIL`).
- A **Python host client** that verifies live hardware results against NIST test vectors and Python `cryptography` (`AESGCM`).

### System Architecture

```mermaid
flowchart LR
    PC["Host PC<br/>Python CLI Client"] <-->|"USB-UART<br/>115200 8N1"| PHY["UART PHY<br/>uart_rx / uart_tx"]
    PHY --> PARSER["22-State Packet Parser<br/>& 256B Output Buffer<br/>(aes_gcm_uart_top)"]
    PARSER <-->|"Handshake + 128-bit Blocks"| GCM["AES-128-GCM Core<br/>(aes_gcm)"]
    GCM <--> AES["AES-128 Core &<br/>Key Expansion"]
    GCM <--> GH["GHASH &<br/>GF(2^128) Multiplier"]
    PARSER --> UI["Status LEDs &<br/>7-Segment Display<br/>(seven_segment_ctrl)"]
```

---

## Repository Structure

```text
├── Code/
│   ├── rtl/                  # Synthesizable Verilog RTL (14 modules)
│   │   ├── aes_gcm_uart_top.v    # Active top-level wrapper (UART + LEDs + 7-seg)
│   │   ├── aes_gcm.v             # Master GCM controller & constant-time tag verify
│   │   ├── aes128_core.v         # Iterative 1-round/cycle AES-128 engine
│   │   ├── aes128_key_expand.v   # 10-cycle key expansion (11 round keys)
│   │   ├── aes_mixcolumns.v      # MixColumns combinational transform
│   │   ├── aes_sbox.v            # Forward AES S-box lookup table
│   │   ├── ghash.v               # GHASH accumulator (FAST_MUL=1 -> 16-cycle mul)
│   │   ├── gf128_mul_8bit.v      # 16-cycle 8-bit digit-serial GF(2^128) multiplier
│   │   ├── gf128_mul.v           # 128-cycle 1-bit reference GF(2^128) multiplier
│   │   ├── axis_aes_gcm.v        # Optional AXI4-Stream wrapper
│   │   ├── uart_rx.v / uart_tx.v # 115200 baud UART transceiver
│   │   ├── seven_segment_ctrl.v  # 8-digit multiplexed 7-segment controller
│   │   └── aes_gcm_fpga_top.v    # Standalone button/LED diagnostic top
│   ├── tb/                   # Self-checking Verilog testbenches (5 suites)
│   │   ├── tb_aes128.v           # FIPS-197 Appendix B & C.1 tests
│   │   ├── tb_aes_gcm.v          # NIST SP 800-38D TC1, TC2, TC4 + tamper reject
│   │   ├── tb_gf128_mul_comp.v   # 1-bit vs 8-bit GF(2^128) equivalence check
│   │   ├── tb_seven_seg.v        # All 5 7-segment display states check
│   │   └── tb_uart_accelerator.v # Full end-to-end UART packet simulation
│   ├── constr/               # Xilinx Design Constraints (XDC)
│   │   ├── nexys_a7_uart.xdc     # Active constraints for aes_gcm_uart_top
│   │   └── nexys_a7.xdc          # Constraints for standalone diagnostic top
│   ├── scripts/              # Optional Vivado TCL automation scripts
│   │   ├── create_project.tcl    # Recreate Vivado project cleanly
│   │   ├── run_sim.tcl           # Run all 5 behavioral testbenches
│   │   ├── build_uart_bitstream.tcl # Synthesize, route, write bitstream & reports
│   │   └── program_fpga.tcl      # Program Nexys A7 over JTAG
│   ├── client/               # Python host verification & interactive tools
│   │   ├── aes_gcm_client.py     # 10-test NIST validation, bench, encrypt/decrypt
│   │   ├── interactive_crypto.py # Plain-text key & message interactive CLI
│   │   └── auto_runner.py        # Automated program + test + bench + session
│   ├── reports/              # Routed utilization & timing summary reports
│   ├── pics/                 # Board setup photos & simulation screenshots
│   └── run_demo.bat          # Windows launcher for auto_runner.py
│
└── LaTeXforReport/
    ├── report.tex            # Master BTP report source
    ├── report.pdf            # Compiled BTP report PDF
    ├── BTP_Presentation.pptx # Final BTP presentation deck
    ├── chapters/             # Chapters 1–5
    ├── frontmatter/          # Cover, acknowledgement, declaration, abstract
    ├── figures/              # Diagrams used in the report
    ├── references.bib        # BibTeX citations
    └── README.md             # LaTeX build notes
```

> **Note:** Vivado generated project directories (`Code/vivado_proj/`) and bitstreams (`*.bit`) are excluded by `.gitignore`. Follow the Vivado GUI or TCL steps below to build from scratch.

---

## Prerequisites

1. **Software**
   - **AMD/Xilinx Vivado** (tested with Vivado **2026.1**; compatible with Vivado 2022.x+ WebPACK/Standard).
   - **Python 3.8+** with packages:
     ```powershell
     pip install pyserial cryptography
     ```
2. **Hardware**
   - **Digilent Nexys A7-100T** FPGA board (`xc7a100tcsg324-1`).
   - Micro-USB cable connected to the board's **PROG/UART** port (`J6`).
   - Jumper **`JP1`** set to **USB/JTAG** and power switch **`SW16`** set to **ON**.

---

## Getting Started Using Vivado GUI (From Scratch)

Follow these steps to create the project, simulate, generate the bitstream, and program the FPGA completely from the Vivado GUI.

### Step 1: Clone the Repository
```bash
git clone https://github.com/HarshaKota24/Implementation-of-AES-128-GCM-on-Artix-7-FPGA.git
cd Implementation-of-AES-128-GCM-on-Artix-7-FPGA
```

### Step 2: Create a New Vivado Project
1. Launch **Vivado** and click **Create Project** under **Quick Start**.
2. Click **Next**, enter a project name (for example `aes_gcm`) and location (for example `Code/vivado_proj`), and click **Next**.
3. Select **RTL Project**, leave *Do not specify sources at this time* **unchecked**, and click **Next**.
4. **Add Design Sources (`Code/rtl/`)**:
   - Click **Add Files**, navigate to `Code/rtl/`, select all `.v` files (`aes_gcm_uart_top.v` and supporting modules), and click **OK**.
   - Click **Next**.
5. **Add Constraints (`Code/constr/`)**:
   - Click **Add Files**, navigate to `Code/constr/`, select **`nexys_a7_uart.xdc`**, and click **OK**.
   - *(Do **not** add `nexys_a7.xdc` to the same active constraint set, as it defines ports for the standalone diagnostic top `aes_gcm_fpga_top`.)*
   - Click **Next**.
6. **Select Default Part**:
   - In the **Parts** tab, filter and select **`xc7a100tcsg324-1`** (Package `csg324`, Speed `-1`), then click **Next** and **Finish**.
7. **Set the Top Module**:
   - In the **Sources** window under **Design Sources**, confirm **`aes_gcm_uart_top`** has the top-module icon (three stacked green boxes). If not, right-click `aes_gcm_uart_top (aes_gcm_uart_top.v)` and select **Set as Top**.

### Step 3: Add Testbenches & Run Behavioral Simulation
1. In the **Sources** window, right-click **Simulation Sources** $\rightarrow$ **Add Sources...**
2. Select **Add or create simulation sources** $\rightarrow$ **Next** $\rightarrow$ **Add Files**.
3. Browse to `Code/tb/`, select all 5 `.v` testbenches (`tb_aes128.v`, `tb_aes_gcm.v`, `tb_gf128_mul_comp.v`, `tb_seven_seg.v`, `tb_uart_accelerator.v`), and click **Finish**.
4. Choose which testbench to run:
   - Expand **Simulation Sources $\rightarrow$ sim_1**, right-click any testbench (start with **`tb_aes_gcm`** or **`tb_uart_accelerator`**), and select **Set as Top**.
5. In the left **Flow Navigator**, click **Run Simulation $\rightarrow$ Run Behavioral Simulation**.
6. Once the simulator opens:
   - If the simulation stops before completion, click **Run All** (`F3`) in the simulation toolbar (especially for `tb_uart_accelerator`, which takes ~7.6 ms of simulated UART traffic).
   - Check the **Tcl Console** tab at the bottom for `ALL PASS`.
   - Click **File $\rightarrow$ Close Simulation** before switching to the next testbench.

### Step 4: Run Synthesis, Implementation & Bitstream Generation
1. In the left **Flow Navigator**:
   - Click **Run Synthesis** (wait until complete).
   - Click **Run Implementation** (wait until complete; verify **0 timing errors / WNS > 0** in the **Timing** summary).
   - Click **Generate Bitstream** under *Program and Debug*.
2. Once bitstream generation finishes, you can optionally review **Open Implemented Design $\rightarrow$ Report Utilization** and **Report Timing Summary**.

### Step 5: Program the Nexys A7 FPGA
1. Connect the **Nexys A7-100T** via micro-USB and turn the power switch **ON**.
2. In **Flow Navigator**, expand **Open Hardware Manager** $\rightarrow$ click **Open Target $\rightarrow$ Auto Connect**.
3. Right-click **`xc7a100t_0`** in the **Hardware** pane (or click **Program device** in the green banner at the top).
4. Ensure the bitstream path points to `aes_gcm_uart_top.bit` and click **Program**.
5. Immediately after programming completes, the onboard 8-digit 7-segment display shows **`AES-WAIT`**.

---

## Optional: Build, Simulate & Program via TCL Scripts

If you prefer running everything from the command line without clicking through the Vivado GUI, run these scripts from the repository root (`Vivado` must be on your `PATH`, or use the full path to `vivado.bat` on Windows):

1. **Create Project Only** *(creates `Code/vivado_proj/aes_gcm.xpr` ready to open in GUI)*:
   ```bash
   vivado -mode batch -source Code/scripts/create_project.tcl
   ```
2. **Run All 5 Behavioral Simulations**:
   ```bash
   vivado -mode batch -source Code/scripts/run_sim.tcl
   ```
3. **Synthesize, Route, Generate Bitstream & Export Reports**:
   ```bash
   vivado -mode batch -source Code/scripts/build_uart_bitstream.tcl
   ```
   Outputs:
   - Bitstream: `Code/vivado_proj/aes_gcm.runs/impl_1/aes_gcm_uart_top.bit`
   - Reports: `Code/reports/aes_gcm_uart_top_utilization_placed.rpt` & `Code/reports/aes_gcm_uart_top_timing_summary_routed.rpt`
4. **Program the FPGA via JTAG**:
   ```bash
   vivado -mode batch -source Code/scripts/program_fpga.tcl
   ```

---

## Running the Host Python Client

Once the Nexys A7 is programmed and displaying **`AES-WAIT`**, run the Python host tools (`COM` port is auto-detected, or pass `--port COMx` / `/dev/ttyUSBx`):

### 1. Run the 10-Test Live Hardware Validation Suite
Verifies **NIST SP 800-38D Cases 1–6** (empty, single-block, 64B multi-block, 60B + 20B AAD partial blocks, GMAC-only), a random 97-byte dynamic payload, and 3 tamper rejection checks (modified tag, modified ciphertext, modified AAD) against Python `AESGCM`:
```bash
python Code/client/aes_gcm_client.py test
```

### 2. Run Interactive Plain-Text Encryption & Decryption
Enter custom plain-text keys, nonces/IVs, AAD headers, and messages directly from your terminal:
```bash
python Code/client/interactive_crypto.py
```

### 3. Run Throughput Benchmark or One-Shot CLI Commands
```bash
# UART + FPGA round-trip throughput benchmark (16B to 256B payloads)
python Code/client/aes_gcm_client.py bench --iter 20

# Single CLI encryption / decryption
python Code/client/aes_gcm_client.py encrypt "Hello FPGA!" --aad "header"
python Code/client/aes_gcm_client.py decrypt <CT_HEX> --tag <TAG_HEX> --key <KEY_HEX> --iv <IV_HEX> --aad "header"
```
On Windows, you can also double-click `Code/run_demo.bat` to auto-detect the board, optionally program the bitstream, run self-tests + benchmark, and open an interactive session.

---

## Onboard Indicators & UART Protocol Reference

### 7-Segment Display States & LEDs (`aes_gcm_uart_top`)

| State | 7-Segment Display | LEDs | Meaning |
| :--- | :--- | :--- | :--- |
| Idle / Reset | `AES-WAIT` (`A E S - W A I t`) | All OFF | Board ready; awaiting `0x55 0xAA` sync header |
| Processing | `AES-bUSY` | `LED0` (`H17`) ON | Receiving UART frame / executing AES-GCM |
| Encrypt Done | `AES-dOnE` | `LED1` (`K15`) ON | Encryption finished; tag & ciphertext returned |
| Decrypt Valid | `AES-PASS` | `LED1` (`K15`) ON | Decryption tag verified (`tag_ok = 1`) |
| Tamper / Fail | `AES-FAIL` | `LED2` (`J13`) ON | Authentication tag mismatch (`tag_ok = 0`) |

### Binary UART Framing (`115200 baud, 8N1`, Big-Endian)

- **Encrypt Request (`CMD = 0x01`)**:
  `[0x55 0xAA] [0x01] [Key: 16B] [IV: 12B] [AAD_LEN: 2B] [DATA_LEN: 4B] [AAD] [Plaintext]` *(max payload: 256B)*
- **Decrypt Request (`CMD = 0x02`)**:
  `[0x55 0xAA] [0x02] [Key: 16B] [IV: 12B] [AAD_LEN: 2B] [DATA_LEN: 4B] [TAG_IN: 16B] [AAD] [Ciphertext]`
- **FPGA Response**:
  `[0x55 0xAA] [STATUS: 1B] [TAG_OUT: 16B] [Payload]` (`STATUS = 0x00` valid / `0x01` auth failed)

---

## Implementation Results (`aes_gcm_uart_top`)

Extracted from the routed reports in `Code/reports/` (**Vivado 2026.1**, **`xc7a100tcsg324-1`**, **100 MHz** constraint):

| Metric | Value | Available | Utilization |
| :--- | :--- | :--- | :--- |
| **Slice LUTs (Logic)** | **4,715** | 63,400 | **7.44%** |
| **Slice Registers (Flip-Flops)** | **7,057** | 126,800 | **5.57%** |
| **Block RAM Tiles** | **0** | 135 | **0.00%** |
| **DSP48E1 Slices** | **0** | 240 | **0.00%** |
| **Routed Setup Slack (WNS)** | **+2.112 ns** | -- | **0 failing endpoints (14,034 total)** |
| **Routed Hold Slack (WHS)** | **+0.010 ns** | -- | **0 failing endpoints (14,034 total)** |

---

## Compiling the BTP Report (`LaTeXforReport/`)

```bash
cd LaTeXforReport
pdflatex -interaction=nonstopmode report.tex
bibtex report
pdflatex -interaction=nonstopmode report.tex
pdflatex -interaction=nonstopmode report.tex
```

This generates `LaTeXforReport/report.pdf` alongside the presentation deck `LaTeXforReport/BTP_Presentation.pptx`.
