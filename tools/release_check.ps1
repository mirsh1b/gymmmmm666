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
    $candidate = Get-ChildItem -LiteralPath $Root -File -Filter 'Godot*console.exe' | Select-Object -First 1
    if ($candidate) { $Godot = $candidate.FullName }
}
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    Write-Host 'Godot 4.4.1+ console executable required. Pass -Godot "C:\path\Godot_v4.4.1-stable_win64_console.exe".'
    exit 2
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$Failed = New-Object 'System.Collections.Generic.List[string]'
function Invoke-GodotTest([string]$Name,[string]$Arguments,[int]$Limit) {
    $Out = Join-Path $Logs "$Name.stdout.log"
    $Err = Join-Path $Logs "$Name.stderr.log"
    Write-Host "Running $Name..."
    $Process = Start-Process -FilePath $Godot -ArgumentList $Arguments -WorkingDirectory $Root -RedirectStandardOutput $Out -RedirectStandardError $Err -PassThru -NoNewWindow
    if (-not $Process.WaitForExit($Limit * 1000)) {
        & taskkill.exe /PID $Process.Id /T /F | Out-Null
        $Failed.Add("$Name (timeout)")
        Write-Host "FAIL $Name (timeout)"
        return $false
    }
    $Process.Refresh()
    $Errors = Select-String -Path $Out,$Err -Pattern 'SCRIPT ERROR:|Parse Error:|ERROR:' -Quiet
    if ($Process.ExitCode -ne 0 -or $Errors) {
        $Failed.Add("$Name (exit $($Process.ExitCode))")
        Write-Host "FAIL $Name"
        return $false
    }
    Write-Host "PASS $Name"
    return $true
}
Push-Location $Root
try {
    $Imported = Invoke-GodotTest 'import' '--headless --editor --path . --import' 240
    if ($Imported) {
        $Tests = @(Get-ChildItem -LiteralPath (Join-Path $Root 'tools') -Filter '*_test.gd' -File | Sort-Object Name)
        if ($AnimationOnly) {
            $Tests = @($Tests | Where-Object { $_.BaseName -match '^(smoke|animation|exercise_motion|walk_style|combat|pc_combat|arena|npc_life|npc_conversation|muscle_tissue|anatomical_body|genetics|optimization|performance)' })
        }
        foreach ($Test in $Tests) {
            $null = Invoke-GodotTest $Test.BaseName "--headless --path . --script res://tools/$($Test.Name)" $TimeoutSeconds
        }
    }
    $Summary = @("Project: $Root", "Godot: $Godot", "Import passed: $Imported", "Tests selected: $($Tests.Count)", "Failures: $($Failed.Count)") + @($Failed)
    $Summary | Set-Content -Encoding UTF8 (Join-Path $Logs 'summary.txt')
    $Summary | ForEach-Object { Write-Host $_ }
    Write-Host "Logs: $Logs"
} finally {
    Pop-Location
}
if ($Failed.Count -gt 0) { exit 1 }
exit 0
