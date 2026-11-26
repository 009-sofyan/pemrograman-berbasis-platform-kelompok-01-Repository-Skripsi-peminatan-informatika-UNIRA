@echo off
REM Pembungkus agar run-mobile.ps1 bisa dijalankan dengan klik ganda
REM tanpa terhalang Execution Policy.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-mobile.ps1" %*
pause
