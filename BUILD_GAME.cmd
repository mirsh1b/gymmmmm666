@echo off
setlocal
pushd "%~dp0" || exit /b 1
if exist "%~dp0game\project.godot" cd /d "%~dp0game"
if not exist "project.godot" goto failed
if not exist "tools\build_windows.py" goto failed
set "CACHE=%LOCALAPPDATA%\DvorBuildCache"
set "PYTHON=%CACHE%\python-3.12.10\tools\python.exe"
if exist "%PYTHON%" goto build
echo Downloading portable Python for the build. No system installation needed.
if not exist "%CACHE%" mkdir "%CACHE%"
curl.exe --fail --location --retry 3 "https://api.nuget.org/v3-flatcontainer/python/3.12.10/python.3.12.10.nupkg" -o "%CACHE%\python-3.12.10.zip.part"
if errorlevel 1 goto failed
move /y "%CACHE%\python-3.12.10.zip.part" "%CACHE%\python-3.12.10.zip" >nul
if errorlevel 1 goto failed
if not exist "%CACHE%\python-3.12.10" mkdir "%CACHE%\python-3.12.10"
tar.exe -xf "%CACHE%\python-3.12.10.zip" -C "%CACHE%\python-3.12.10"
if errorlevel 1 goto failed
if not exist "%PYTHON%" goto failed
:build
"%PYTHON%" tools\build_windows.py
if errorlevel 1 goto failed
echo.
echo Finished. Open pc-dist for Dvor.exe and the ready-to-share ZIP.
explorer.exe "%CD%\pc-dist"
pause
popd
exit /b 0
:failed
echo.
echo Build did not complete. Read the message above and pc-dist logs if present.
pause
popd
exit /b 1
