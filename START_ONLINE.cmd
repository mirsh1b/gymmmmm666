@echo off
setlocal
cd /d "%~dp0"
if exist "%~dp0game\project.godot" cd /d "%~dp0game"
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
set "DATA_DIR=%CD%\online\data"
set "BUILDS_DIR=%CD%\online\builds"
rem Keep existing untracked host saves and builds from pre-migration checkouts.
if exist "%~dp0online\data" set "DATA_DIR=%~dp0online\data"
if exist "%~dp0online\builds" set "BUILDS_DIR=%~dp0online\builds"
"online\.venv\Scripts\python.exe" online\host.py --data "%DATA_DIR%" --builds "%BUILDS_DIR%"
pause
