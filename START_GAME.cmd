@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "GAME_DIR=%CD%"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\pc-dist\Dvor.exe" set "GAME_DIR=%CD%\pc-dist"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\build\windows\Dvor.exe" set "GAME_DIR=%CD%\build\windows"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\game\ready-dist\Dvor.exe" set "GAME_DIR=%CD%\game\ready-dist"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\game\pc-dist\Dvor.exe" set "GAME_DIR=%CD%\game\pc-dist"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\game\build\windows\Dvor.exe" set "GAME_DIR=%CD%\game\build\windows"
if exist "%GAME_DIR%\Dvor.exe" goto packaged
if exist "%~dp0game\project.godot" cd /d "%~dp0game"
if not exist "project.godot" goto missing
if not exist "tools\launch_pc.py" goto missing
where py >nul 2>nul
if errorlevel 1 (
    echo Install Python 3.11 or newer from python.org first.
    goto failed
)
py -3 tools\launch_pc.py
if errorlevel 1 goto failed
goto done
:packaged
if exist "%GAME_DIR%\DvorLauncher.exe" (
    start "" /D "%GAME_DIR%" "%GAME_DIR%\DvorLauncher.exe"
    if errorlevel 1 goto failed
    goto done
)
if not exist "%GAME_DIR%\Dvor.pck" if exist "%GAME_DIR%\version.txt" (
    echo WARNING: Dvor.pck is missing. Extract the entire archive if the game fails to open.
)
if not exist "%GAME_DIR%\DvorServer.exe" echo DvorServer.exe missing. Hosting is unavailable; guest and offline play are available.
start "" /D "%GAME_DIR%" "%GAME_DIR%\Dvor.exe" --log-file "%GAME_DIR%\dvor-session.log"
if errorlevel 1 goto failed
goto done
:missing
echo Extract the complete Windows archive or the complete source repository.
:failed
pause
popd
exit /b 1
:done
popd
exit /b 0
