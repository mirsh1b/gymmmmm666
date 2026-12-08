@echo off
setlocal
pushd "%~dp0" || (
    echo Cannot open the game folder.
    pause
    exit /b 1
)
set "GAME_DIR=%CD%"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\pc-dist\Dvor.exe" set "GAME_DIR=%CD%\pc-dist"
if not exist "%GAME_DIR%\Dvor.exe" if exist "%CD%\build\windows\Dvor.exe" set "GAME_DIR=%CD%\build\windows"
if not exist "%GAME_DIR%\Dvor.exe" (
    echo Dvor.exe was not found.
    echo Download the Windows game archive from GitHub Actions.
    echo Extract ALL files into this folder or into pc-dist.
    pause
    popd
    exit /b 1
)
if not exist "%GAME_DIR%\DvorServer.exe" (
    echo DvorServer.exe is missing. Offline play is still available.
    echo For co-op, extract the complete Windows archive.
    pause
)
start "" /D "%GAME_DIR%" "%GAME_DIR%\Dvor.exe" %*
if errorlevel 1 (
    echo Could not start Dvor.exe.
    pause
    popd
    exit /b 1
)
popd
exit /b 0
