@echo off
setlocal
echo ========================================================
echo      AES-128-GCM Artix-7 Nexys A7 Interactive Client
echo ========================================================
cd /d "%~dp0"
python client\interactive_crypto.py
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo Script ended with code %ERRORLEVEL%.
    pause
)
