@echo off
setlocal
cd /d "%~dp0"
if not exist "tgstation.dmb" (
  echo Missing compiled server. Extract the entire ZIP first.
  pause
  exit /b 1
)
if not exist "config\ezdb.txt" (
  echo No bundled local database setup was detected.
  echo Run SETUP_LOCAL_DATABASE.cmd first, or configure a dedicated local database in config\dbconfig.txt.
  echo Chappy Puncher requires SQL. Do not use the production database.
  pause
  exit /b 1
)
set "DD="
for %%X in (dreamdaemon.exe) do if not "%%~$PATH:X"=="" set "DD=%%~$PATH:X"
if not defined DD if exist "%ProgramFiles(x86)%\BYOND\bin\dreamdaemon.exe" set "DD=%ProgramFiles(x86)%\BYOND\bin\dreamdaemon.exe"
if not defined DD if exist "%ProgramFiles%\BYOND\bin\dreamdaemon.exe" set "DD=%ProgramFiles%\BYOND\bin\dreamdaemon.exe"
if not defined DD (
  for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\WOW6432Node\Dantom\BYOND" /v installpath 2^>nul') do if exist "%%B\bin\dreamdaemon.exe" set "DD=%%B\bin\dreamdaemon.exe"
)
if not defined DD (
  for /f "tokens=2,*" %%A in ('reg query "HKLM\SOFTWARE\Dantom\BYOND" /v installpath 2^>nul') do if exist "%%B\bin\dreamdaemon.exe" set "DD=%%B\bin\dreamdaemon.exe"
)
if not defined DD (
  echo BYOND DreamDaemon was not found. Install BYOND 516.1667, then retry.
  echo Alternatively open tgstation.dmb manually using DreamDaemon in Trusted mode on port 1337.
  pause
  exit /b 1
)
echo Starting private test server on port 1337.
echo Join using byond://127.0.0.1:1337 after initialization.
start "" "%DD%" "%CD%\tgstation.dmb" 1337 -trusted
