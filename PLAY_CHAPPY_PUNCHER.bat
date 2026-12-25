@echo off
cd /d "%~dp0"
echo Starting Chappy Puncher. No compiling is required.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0START_CHAPPY_PUNCHER.ps1"
if errorlevel 1 (
  echo.
  echo Startup failed. Copy the error above when asking for help.
)
pause
