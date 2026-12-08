param(
    [string]$Godot = $env:GODOT_EXE,
    [switch]$AnimationOnly,
    [int]$TimeoutSeconds = 180
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$RunId = Get-Date -Format 'yyyyMMdd-HHmmss'
$Logs = Join-Path $env:TEMP "Dvor-release-tests-$RunId"
New-Item -ItemType Directory -Force -Path $Logs | Out-Null
if (-not $Godot) {
    $cmd = Get-Command godot4, godot -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot) {
    $Folders = @($Root, (Split-Path -Parent $Root))
    if ($env:LOCALAPPDATA) { $Folders += (Join-Path $env:LOCALAPPDATA 'DvorBuildCache\godot-4.4.1') }
    foreach ($Folder in $Folders) {
        if (-not (Test-Path -LiteralPath $Folder)) { continue }
        $candidate = Get-ChildItem -LiteralPath $Folder -File -Filter 'Godot*console.exe' | Select-Object -First 1
        if ($candidate) { $Godot = $candidate.FullName; break }
    }
}
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    Write-Host 'Godot 4.4.1+ console executable required. Pass -Godot "C:\path\Godot_v4.4.1-stable_win64_console.exe".'
    exit 2
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
# All regression runs must use the isolated project and user directory.
$Py = Get-Command py -ErrorAction SilentlyContinue
$PythonExe = $null
$PythonPrefix = @()
if ($Py) {
    $PythonExe = $Py.Source
    $PythonPrefix = @('-3')
} elseif ($env:LOCALAPPDATA) {
    $Portable = Join-Path $env:LOCALAPPDATA 'DvorBuildCache\python-3.12.10\tools\python.exe'
    if (Test-Path -LiteralPath $Portable) { $PythonExe = $Portable }
}
if (-not $PythonExe) {
    $Installed = Get-Command python -ErrorAction SilentlyContinue
    if ($Installed) { $PythonExe = $Installed.Source }
}
if ($PythonExe) {
    & $PythonExe @PythonPrefix -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)'
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'Python 3.11+ is required for isolated regression testing.'
        exit 2
    }
    $AuditArgs = @((Join-Path $PSScriptRoot 'project_audit.py'), '--godot', $Godot, '--logs', $Logs, '--timeout', "$TimeoutSeconds")
    if ($AnimationOnly) { $AuditArgs += '--animation-only' }
    else {
        & $PythonExe @PythonPrefix -c 'import aiohttp' 2>$null
        if ($LASTEXITCODE -eq 0) { $AuditArgs += '--network' }
        else { Write-Host 'Network tests skipped: install aiohttp using online/requirements.txt.' }
    }
    & $PythonExe @PythonPrefix @AuditArgs
    exit $LASTEXITCODE
}
# Never run save-writing tests against the live player profile.
Write-Host 'Python 3.11+ is required for safe isolated tests. Install Python or run BUILD_GAME.cmd to prepare the bundled toolchain.'
exit 2
