# AES-128-GCM on Artix-7

**B.Tech. Project (CSP-400A)** — Department of Computer Science and Engineering, IIT Roorkee  
**Students:** Harshavardhan (23114049), Hanuma Nihar (23114110)  
**Supervisor:** Dr. Rajat Sadhukhan · **Academic year:** 2026–2027

This repository contains the Verilog implementation, host tools, testbenches,
Vivado reports, and the current LaTeX report for an AES-128-GCM FPGA
accelerator targeting the Nexys A7-100T.

## Repository layout

```text
Code/             RTL, testbenches, host client, constraints, scripts, reports
LaTeXforReport/   LaTeX source, bibliography, figures (TikZ), and report.pdf
```

Vivado run databases and generated bitstreams are omitted. The TCL scripts
recreate the project from the checked-in RTL, testbenches, and constraints.

## Build the report

From `LaTeXforReport/`, run:

```text
pdflatex -interaction=nonstopmode report.tex
bibtex report
pdflatex -interaction=nonstopmode report.tex
pdflatex -interaction=nonstopmode report.tex
```

## Simulate the design

With Vivado installed, run from the repository root:

```text
vivado -mode batch -source Code/scripts/run_sim.tcl
```

## Implementation snapshot

The report uses the routed `aes_gcm_uart_top` timing summary and placed
utilization report in `Code/reports/`. For the 100 MHz target, those reports
show 4,704 LUTs, 7,023 registers, zero BRAM/DSP blocks, and +1.806 ns WNS.
The separate diagnostic top has different figures and is reported separately
in its source reports.

GitHub: https://github.com/HarshaKota24/Implementation-of-AES-128-GCM-on-Artix-7-FPGA
