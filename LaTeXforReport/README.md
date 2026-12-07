# AES-128-GCM BTP Report

This directory contains the LaTeX source and generated PDF for the BTP report.
The repository should keep this directory beside `Code/` at its root.

GitHub repository: https://github.com/HarshaKota24/Implementation-of-AES-128-GCM-on-Artix-7-FPGA.git

## Build

From this directory, run:

```text
pdflatex -interaction=nonstopmode report.tex
bibtex report
pdflatex -interaction=nonstopmode report.tex
pdflatex -interaction=nonstopmode report.tex
```

The similarity target is below 10 percent. Similarity depends on the
institution's Turnitin configuration and must be confirmed with its report.
