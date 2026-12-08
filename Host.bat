@echo off
setlocal
cd /d "%~dp0"
if not exist version.txt (echo Extract the complete Windows build first. & pause & exit /b 1)
if not exist online\host.py (echo Missing online\host.py. & pause & exit /b 1)
py -3 -m pip install -r online\requirements.txt
if errorlevel 1 (echo Install Python 3 and try again. & pause & exit /b 1)
py -3 online\host.py --native-version-file version.txt
pause
