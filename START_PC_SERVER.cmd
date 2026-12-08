@echo off
setlocal
cd /d "%~dp0"
if not exist version.txt (echo Missing version.txt. Use a complete Windows build. & pause & exit /b 1)
set /p DESKTOP_BUILD=<version.txt
set "DATA_DIR=%~dp0online\data"
if not "%~1"=="" set "DATA_DIR=%~1"
where py >nul 2>nul || (echo Install Python 3.11+ from python.org first. & pause & exit /b 1)
if not exist "online\.venv\Scripts\python.exe" (
  py -3 -m venv "online\.venv"
  if errorlevel 1 (pause & exit /b 1)
)
"online\.venv\Scripts\python.exe" -m pip install -r online\requirements.txt
if errorlevel 1 (pause & exit /b 1)
echo Save directory: "%DATA_DIR%"
echo Install cloudflared for external play if needed.
"online\.venv\Scripts\python.exe" online\host.py --desktop-only --desktop-build "%DESKTOP_BUILD%" --data "%DATA_DIR%"
pause
