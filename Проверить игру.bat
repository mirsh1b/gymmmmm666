@echo off
setlocal
set "CHECK_SCRIPT=%~dp0game\tools\release_check.ps1"
if not exist "%CHECK_SCRIPT%" set "CHECK_SCRIPT=%~dp0tools\release_check.ps1"
if not defined GODOT_EXE for %%F in ("%~dp0Godot*console.exe") do if exist "%%~fF" set "GODOT_EXE=%%~fF"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%CHECK_SCRIPT%" %*
set "RESULT=%ERRORLEVEL%"
echo Exit code: %RESULT%
pause
exit /b %RESULT%
