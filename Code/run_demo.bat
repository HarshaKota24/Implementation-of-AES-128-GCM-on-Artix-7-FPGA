@echo off
setlocal
echo ========================================================
echo      AES-128-GCM Artix-7 Nexys A7 Auto-Launcher
echo ========================================================
set "PATH=E:\Vivado\2026.1\Vivado\bin;%PATH%"

python client\auto_runner.py
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo Script ended with code %ERRORLEVEL%.
    pause
)
