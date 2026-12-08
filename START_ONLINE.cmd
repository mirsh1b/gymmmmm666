@echo off
setlocal
cd /d "%~dp0"
where py >nul 2>nul || (echo Install Python 3.11+ from python.org first. & pause & exit /b 1)
where gh >nul 2>nul || (echo Install GitHub CLI: winget install --id GitHub.cli -e & pause & exit /b 1)
gh auth status >nul 2>nul || gh auth login
if errorlevel 1 (echo GitHub login failed. & pause & exit /b 1)
if not exist "online\.venv\Scripts\python.exe" (
  py -3 -m venv "online\.venv"
  if errorlevel 1 (pause & exit /b 1)
)
"online\.venv\Scripts\python.exe" -m pip install -r online\requirements.txt
if errorlevel 1 (pause & exit /b 1)
where cloudflared >nul 2>nul || echo Install Cloudflare tunnel for remote play: winget install --id Cloudflare.cloudflared -e
"online\.venv\Scripts\python.exe" online\host.py
pause
