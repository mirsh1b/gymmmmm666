[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path $env:TEMP "DvorEngineComparison"),
    [string]$Godot441Path = "",
    [string]$Godot472Path = ""
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$WorkRoot = Join-Path $env:TEMP "DvorGodotEngineComparison"
$env:APPDATA = Join-Path $WorkRoot "AppData\Roaming"
$env:LOCALAPPDATA = Join-Path $WorkRoot "AppData\Local"
New-Item -ItemType Directory -Force -Path $env:APPDATA,$env:LOCALAPPDATA | Out-Null
$OutputPath = [System.IO.Path]::GetFullPath($OutputPath)

New-Item -ItemType Directory -Force -Path $WorkRoot | Out-Null
if (Test-Path $OutputPath) { Remove-Item -Recurse -Force $OutputPath }
New-Item -ItemType Directory -Force -Path $OutputPath | Out-Null

function Get-GodotEngine {
    param([string]$Version, [string]$ProvidedPath)
    if (-not [string]::IsNullOrWhiteSpace($ProvidedPath)) {
        if (-not (Test-Path $ProvidedPath)) { throw "Godot executable not found: $ProvidedPath" }
        return (Resolve-Path $ProvidedPath).Path
    }
    $folder = Join-Path $WorkRoot ("Godot-" + $Version)
    $exeName = "Godot_v$Version-stable_win64.exe"
    $exePath = Join-Path $folder $exeName
    if (Test-Path $exePath) { return $exePath }
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $zipPath = Join-Path $folder ($exeName + ".zip")
    $url = "https://github.com/godotengine/godot-builds/releases/download/$Version-stable/$exeName.zip"
    Write-Host "Downloading Godot $Version..."
    Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing
    Expand-Archive -Path $zipPath -DestinationPath $folder -Force
    if (-not (Test-Path $exePath)) {
        $found = Get-ChildItem -Path $folder -Filter $exeName -Recurse | Select-Object -First 1
        if ($null -eq $found) { throw "Godot $Version executable was not found in the downloaded archive." }
        $exePath = $found.FullName
    }
    return $exePath
}

function Copy-GameProject {
    param([string]$Source, [string]$Destination)
    if (Test-Path $Destination) { Remove-Item -Recurse -Force $Destination }
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    & robocopy $Source $Destination /E /XD .godot build /NFL /NDL /NJH /NJS | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Could not copy the game project to $Destination" }
}

function Invoke-Import {
    param([string]$Engine, [string]$Project, [string]$LogPath)
    Push-Location $Project
    try {
        & $Engine --headless --editor --path . --import *> $LogPath
        return ($LASTEXITCODE -eq 0)
    } finally {
        Pop-Location
    }
}

function Invoke-Benchmark {
    param([string]$Engine, [string]$Project, [string]$ResultFolder, [string]$Label)
    New-Item -ItemType Directory -Force -Path $ResultFolder | Out-Null
    $runLog = Join-Path $ResultFolder "run.log"
    $runError = Join-Path $ResultFolder "run-error.log"
    $gpuLog = Join-Path $ResultFolder "nvidia-smi.csv"
    $gpuError = Join-Path $ResultFolder "nvidia-smi-error.log"
    $nvidia = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    $monitor = $null
    if ($null -ne $nvidia) {
        try {
            $monitor = Start-Process -FilePath $nvidia.Source -ArgumentList @('--query-gpu=timestamp,name,utilization.gpu,memory.used,temperature.gpu,power.draw','--format=csv,noheader','-lms','500') -PassThru -WindowStyle Hidden -RedirectStandardOutput $gpuLog -RedirectStandardError $gpuError
        } catch {
            Write-Warning "Could not start NVIDIA telemetry: $_"
        }
    }
    $exitCode = 1
    Push-Location $Project
    try {
        $arguments = '--path . --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --script res://tools/engine_benchmark.gd -- --benchmark "--output=' + $ResultFolder + '"'
        $process = Start-Process -FilePath $Engine -ArgumentList $arguments -WorkingDirectory $Project -PassThru -RedirectStandardOutput $runLog -RedirectStandardError $runError
        $memoryCsv = Join-Path $ResultFolder "process-memory.csv"
        "timestamp,working_set_mb,private_mb,cpu_seconds" | Set-Content -Path $memoryCsv -Encoding UTF8
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        while ($true) {
            $process.Refresh()
            if ($process.HasExited) { break }
            $sample = Get-Process -Id $process.Id -ErrorAction SilentlyContinue
            if ($null -ne $sample) {
                $sampleLine = "{0},{1},{2},{3}" -f (Get-Date -Format o),[math]::Round($sample.WorkingSet64 / 1MB,1),[math]::Round($sample.PrivateMemorySize64 / 1MB,1),[math]::Round($sample.CPU,2)
                Add-Content -Path $memoryCsv -Value $sampleLine
            }
            if ($stopwatch.Elapsed.TotalSeconds -gt 900) {
                Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
                throw "$Label benchmark timed out after 15 minutes."
            }
            Start-Sleep -Milliseconds 500
        }
        $process.Refresh()
        $exitCode = $process.ExitCode
    } finally {
        Pop-Location
        if ($null -ne $monitor -and -not $monitor.HasExited) {
            Stop-Process -Id $monitor.Id -Force -ErrorAction SilentlyContinue
        }
    }
    if ($exitCode -ne 0) { throw "$Label benchmark exited with code $exitCode. See $runLog" }
    if (-not (Test-Path (Join-Path $ResultFolder "benchmark.json"))) {
        throw "$Label benchmark did not create benchmark.json. See $runLog"
    }
}

function Get-GpuTelemetrySummary {
    param([string]$CsvPath)
    if (-not (Test-Path $CsvPath)) { return "NVIDIA telemetry unavailable (nvidia-smi not installed or did not start)" }
    $rows = @(Import-Csv -Path $CsvPath -Header timestamp,name,utilization,memory,temperature,power | Where-Object { $_.utilization -match '\d' })
    if ($rows.Count -eq 0) { return "NVIDIA telemetry produced no samples" }
    $util = @($rows | ForEach-Object { [double](($_.utilization -replace '[^0-9.]','')) })
    $mem = @($rows | ForEach-Object { [double](($_.memory -replace '[^0-9.]','')) })
    $temp = @($rows | ForEach-Object { [double](($_.temperature -replace '[^0-9.]','')) })
    $utilStats = $util | Measure-Object -Average -Maximum
    $memStats = $mem | Measure-Object -Average -Maximum
    $tempStats = $temp | Measure-Object -Average -Maximum
    return "GPU utilization avg/max $([math]::Round($utilStats.Average,1))/$([math]::Round($utilStats.Maximum,1))%; VRAM avg/max $([math]::Round($memStats.Average,0))/$([math]::Round($memStats.Maximum,0)) MB; temperature avg/max $([math]::Round($tempStats.Average,1))/$([math]::Round($tempStats.Maximum,1)) C"
}

function Get-ProcessMemorySummary {
    param([string]$CsvPath)
    if (-not (Test-Path $CsvPath)) { return "process memory samples unavailable" }
    $rows = @(Import-Csv -Path $CsvPath | Where-Object { $_.working_set_mb -match '\d' })
    if ($rows.Count -eq 0) { return "process memory samples unavailable" }
    $working = @($rows | ForEach-Object { [double]$_.working_set_mb })
    $private = @($rows | ForEach-Object { [double]$_.private_mb })
    $workingStats = $working | Measure-Object -Average -Maximum
    $privateStats = $private | Measure-Object -Average -Maximum
    return "working set avg/max $([math]::Round($workingStats.Average,0))/$([math]::Round($workingStats.Maximum,0)) MB; private bytes avg/max $([math]::Round($privateStats.Average,0))/$([math]::Round($privateStats.Maximum,0)) MB"
}

$godot441 = Get-GodotEngine -Version "4.4.1" -ProvidedPath $Godot441Path
$godot472 = Get-GodotEngine -Version "4.7.2" -ProvidedPath $Godot472Path

$cpu = (Get-CimInstance Win32_Processor | Select-Object -First 1 -ExpandProperty Name)
$gpu = (Get-CimInstance Win32_VideoController | Select-Object -First 1 -ExpandProperty Name)
$ramGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)
@(
    "CPU: $cpu"
    "GPU: $gpu"
    "RAM: $ramGB GB"
    "Resolution: 1920x1080"
    "Renderer: Forward+ / Vulkan"
    "Physics: 60 Hz"
    "Preset: Ultra"
) | Set-Content -Path (Join-Path $OutputPath "hardware.txt") -Encoding UTF8

$current441 = Join-Path $WorkRoot "current-4.4.1"
$current472 = Join-Path $WorkRoot "current-4.7.2"
Copy-GameProject -Source $ProjectRoot -Destination $current441
Copy-GameProject -Source $ProjectRoot -Destination $current472

$settingsPath = Join-Path $current441 "project.godot"
$settings = Get-Content -Path $settingsPath -Raw
$patched = $settings.Replace('PackedStringArray("4.7", "Forward Plus")','PackedStringArray("4.4", "Forward Plus")')
if ($patched -eq $settings) { throw "Could not set the temporary Godot 4.4 compatibility feature in the copied project." }
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($settingsPath,$patched,$utf8NoBom)

$baselineFolder = ""
Write-Host "Testing the current source with Godot 4.4.1..."
try {
    $oldImportOk = Invoke-Import -Engine $godot441 -Project $current441 -LogPath (Join-Path $OutputPath "current-4.4.1-import.log")
    if ($oldImportOk) {
        Invoke-Benchmark -Engine $godot441 -Project $current441 -ResultFolder (Join-Path $OutputPath "current-4.4.1") -Label "Godot 4.4.1 current-source"
        $baselineFolder = "current-4.4.1"
    } else {
        Write-Warning "Current source does not import in Godot 4.4.1. Trying the pre-migration snapshot."
    }
} catch {
    Write-Warning "Current source could not be benchmarked on Godot 4.4.1: $_"
}

if ([string]::IsNullOrEmpty($baselineFolder)) {
    try {
        $legacyCommit = "638f6c919edbcc99eafbb5b7b338bd7cbcbf5262"
        $legacyZip = Join-Path $WorkRoot "legacy-source.zip"
        $legacyExtract = Join-Path $WorkRoot "legacy-source"
        if (Test-Path $legacyExtract) { Remove-Item -Recurse -Force $legacyExtract }
        New-Item -ItemType Directory -Force -Path $legacyExtract | Out-Null
        Write-Host "Downloading the pre-migration project snapshot..."
        Invoke-WebRequest -Uri "https://github.com/mirsh1b/gymmmmm666/archive/$legacyCommit.zip" -OutFile $legacyZip -UseBasicParsing
        Expand-Archive -Path $legacyZip -DestinationPath $legacyExtract -Force
        $legacyRoot = Get-ChildItem -Path $legacyExtract -Directory | Select-Object -First 1
        $legacyProject = Join-Path $legacyRoot.FullName "game"
        Copy-Item -Path (Join-Path $ProjectRoot "tools/engine_benchmark.gd") -Destination (Join-Path $legacyProject "tools/engine_benchmark.gd") -Force
        $legacyLog = Join-Path $OutputPath "legacy-4.4.1-import.log"
        if (Invoke-Import -Engine $godot441 -Project $legacyProject -LogPath $legacyLog) {
            Invoke-Benchmark -Engine $godot441 -Project $legacyProject -ResultFolder (Join-Path $OutputPath "legacy-4.4.1") -Label "Godot 4.4.1 historical"
            $baselineFolder = "legacy-4.4.1"
        } else {
            Write-Warning "Historical project did not import in Godot 4.4.1. See $legacyLog"
        }
    } catch {
        Write-Warning "Historical Godot 4.4.1 fallback was unavailable: $_"
    }
}

Write-Host "Running Godot 4.7.2 on the current source..."
$newImportLog = Join-Path $OutputPath "current-4.7.2-import.log"
if (-not (Invoke-Import -Engine $godot472 -Project $current472 -LogPath $newImportLog)) {
    throw "Current source failed to import in Godot 4.7.2. See $newImportLog"
}
Invoke-Benchmark -Engine $godot472 -Project $current472 -ResultFolder (Join-Path $OutputPath "current-4.7.2") -Label "Godot 4.7.2 current-source"

$new = Get-Content -Path (Join-Path $OutputPath "current-4.7.2/benchmark.json") -Raw | ConvertFrom-Json
$old = $null
if (-not [string]::IsNullOrEmpty($baselineFolder)) {
    $old = Get-Content -Path (Join-Path $OutputPath "$baselineFolder/benchmark.json") -Raw | ConvertFrom-Json
}
$report = @(
    "# Godot 4.4.1 vs 4.7.2 on this PC"
    ""
    "Hardware: $cpu; $gpu; $ramGB GB RAM."
    "Resolution: 1920x1080; Forward+ / Vulkan; Ultra; 60 Hz physics; VSync disabled."
    ""
)
if ($null -ne $old) {
    if ($baselineFolder -eq "current-4.4.1") {
        $report += "Baseline: same current source on Godot 4.4.1 (direct engine A/B)."
    } else {
        $report += "Baseline: pre-migration source snapshot on Godot 4.4.1. This is an end-to-end comparison, not a pure engine-only A/B."
    }
    $report += ""
    $report += "| Scene | Avg FPS old -> new | FPS delta | 1% low old -> new | P95 ms old -> new | RAM MB old -> new | VRAM MB old -> new |"
    $report += "|---|---:|---:|---:|---:|---:|---:|"
    foreach ($scene in @("clear_day","rain_day","snow_day","night")) {
        $o = $old.scenarios.$scene
        $n = $new.scenarios.$scene
        if ($null -eq $o -or $null -eq $n) { continue }
        $fpsDelta = 0.0
        if ([double]$o.fps_avg -gt 0) { $fpsDelta = (([double]$n.fps_avg / [double]$o.fps_avg) - 1.0) * 100.0 }
        $report += "| $scene | $([math]::Round($o.fps_avg,1)) -> $([math]::Round($n.fps_avg,1)) | $([math]::Round($fpsDelta,1))% | $([math]::Round($o.fps_1_percent_low,1)) -> $([math]::Round($n.fps_1_percent_low,1)) | $([math]::Round($o.frame_ms_p95,2)) -> $([math]::Round($n.frame_ms_p95,2)) | $([math]::Round($o.system_memory_mb_avg,0)) -> $([math]::Round($n.system_memory_mb_avg,0)) | $([math]::Round($o.video_memory_mb_avg,0)) -> $([math]::Round($n.video_memory_mb_avg,0)) |"
    }
} else {
    $report += "No Godot 4.4.1 baseline could be run. See the import logs. Godot 4.7.2 results are still available in current-4.7.2/benchmark.json."
}
$report += ""
$report += "Godot 4.7.2 process memory: $(Get-ProcessMemorySummary (Join-Path $OutputPath 'current-4.7.2/process-memory.csv'))"
$report += "Godot 4.7.2 GPU telemetry: $(Get-GpuTelemetrySummary (Join-Path $OutputPath 'current-4.7.2/nvidia-smi.csv'))"
if (-not [string]::IsNullOrEmpty($baselineFolder)) {
    $report += "Godot 4.4.1 process memory: $(Get-ProcessMemorySummary (Join-Path $OutputPath "$baselineFolder/process-memory.csv"))"
    $report += "Godot 4.4.1 GPU telemetry: $(Get-GpuTelemetrySummary (Join-Path $OutputPath "$baselineFolder/nvidia-smi.csv"))"
}
$report += "Frame-time spikes and full samples are in benchmark.json. The script uses temporary APPDATA/LOCALAPPDATA folders so neither engine can overwrite the player's real save data."
$report | Set-Content -Path (Join-Path $OutputPath "comparison.md") -Encoding UTF8

$zipPath = "$OutputPath.zip"
if (Test-Path $zipPath) { Remove-Item -Force $zipPath }
Compress-Archive -Path (Join-Path $OutputPath "*") -DestinationPath $zipPath -Force
Write-Host ""
Write-Host "Benchmark finished."
Write-Host "Report: $(Join-Path $OutputPath 'comparison.md')"
Write-Host "Archive: $zipPath"
