@echo off
setlocal
cd /d "%~dp0"
echo This sets up a fresh portable MariaDB instance for this test folder.
echo The repository's EZDB helper downloads dependencies on first run.
echo Keep this test server private and do not reuse a production database.
echo The database uses port 1338 and a randomly generated password.
pause
call "tools\bootstrap\python.bat" -m ezdb --port 1338
if errorlevel 1 (
  echo Database setup did not complete. See the error above and CHAPPY_TEST_README.txt.
  pause
  exit /b 1
)
if not exist "config\ezdb.txt" (
  echo Database configuration missing. Setup did not finish.
  pause
  exit /b 1
)
echo Local database prepared. Run START_CHAPPY_PUNCHER.cmd.
pause
