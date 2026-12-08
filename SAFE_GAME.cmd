@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "GAME_DIR=%CD%"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\game\pc-dist\Dvor.exe" set "GAME_DIR=%CD%\game\pc-dist"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\pc-dist\Dvor.exe" set "GAME_DIR=%CD%\pc-dist"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\game\build\windows\Dvor.exe" set "GAME_DIR=%CD%\game\build\windows"
if not exist "%GAME_DIR%\Dvor.exe" goto missing
cd /d "%GAME_DIR%"
echo Starting DVOR with the OpenGL compatibility renderer.
echo Existing saves are not changed by this launcher.
start "" /wait "%GAME_DIR%\Dvor.exe" --rendering-method gl_compatibility --log-file "%GAME_DIR%\dvor-safe.log"
if errorlevel 1 (
    echo Game exited with an error. Read dvor-safe.log.
    pause
)
popd
exit /b
:missing
echo Extract the complete Windows build first.
pause
popd
exit /b 1
