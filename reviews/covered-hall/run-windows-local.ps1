param([Parameter(Mandatory)][string]$Godot, [Parameter(Mandatory)][string]$Baseline, [Parameter(Mandatory)][string]$Candidate, [Parameter(Mandatory)][string]$Evidence)
$ErrorActionPreference="Stop"
if (-not $IsWindows -and $env:OS -ne "Windows_NT") { throw "Windows PC or runner required" }
$engine = & $Godot --version
if ("$engine" -notlike "4.7.2.stable.official*") { throw "Use official 4.7.2 console executable" }
$shaA=git -C $Baseline rev-parse HEAD; $shaB=git -C $Candidate rev-parse HEAD
$treeB=git -C $Candidate rev-parse "HEAD^{tree}"
if ($shaA -ne "388e09b82457691e9031fb7a2f75eec62a5ade1c" -or $treeB -ne "ea33966e01cb6ce962ab2f5bf094bfa01d80cb5c") { throw "Unexpected #664 baseline or candidate source tree" }
if ((git -C $Baseline diff --name-only HEAD) -or (git -C $Candidate diff --name-only HEAD)) { throw "Use clean checkouts" }
if (Test-Path $Evidence) { if (@(Get-ChildItem -Force $Evidence).Count -gt 0) { throw "Use a fresh empty evidence directory" } }
$fixture=(Resolve-Path (Join-Path $PSScriptRoot "hall_native_review.gd")).Path
$baseGame=(Resolve-Path (Join-Path $Baseline "game")).Path
$candGame=(Resolve-Path (Join-Path $Candidate "game")).Path
foreach ($proj in @($baseGame,$candGame)) {
  & $Godot --path $proj --headless --editor --import
  if ($LASTEXITCODE -ne 0) { throw "Import failed" }
}
foreach ($phase in @("A1","B1")) {
  $root=if($phase.StartsWith("A")) { $baseGame } else { $candGame }
  $dst=(New-Item -ItemType Directory -Force (Join-Path $Evidence $phase)).FullName
  $env:MAP06_NATIVE_OUT=$dst
  & $Godot --path $root --windowed --resolution 960x540 --rendering-method forward_plus --rendering-driver d3d12 --audio-driver Dummy --disable-vsync --script $fixture --log-file "$dst/godot.log"
  if ($LASTEXITCODE -ne 0 -or !(Test-Path "$dst/native.json") -or @(Get-ChildItem "$dst/*.png").Count -ne 1) { throw "No complete native result: $phase" }
  if (Select-String -Path "$dst/godot.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:') { throw "Engine error: $phase" }
  if ($phase.StartsWith("A")) { $shaA | Set-Content "$dst/sha.txt" } else { $shaB | Set-Content "$dst/sha.txt" }
}

$a=Get-Content -Raw (Join-Path $Evidence "A1/native.json") | ConvertFrom-Json
$b=Get-Content -Raw (Join-Path $Evidence "B1/native.json") | ConvertFrom-Json
if ($a.views.entry.actual_dimensions -ne $b.views.entry.actual_dimensions -or $a.views.entry.eye -ne $b.views.entry.eye -or $a.views.entry.look_at -ne $b.views.entry.look_at -or $a.adapter -ne $b.adapter) { throw "A/B dimensions, camera or device mismatch" }
if ($a.floor.material -ne "StandardMaterial3D" -or $b.floor.material -ne "ShaderMaterial" -or $b.floor.material_path -ne "res://environment/hall_rubber.tres" -or $a.floor.triangles -ne 12 -or $b.floor.triangles -ne 12 -or $a.floor.origin -ne $b.floor.origin) { throw "Wrong A/B slab or material" }
Write-Host "Verified same native frame dimensions:" $a.views.entry.actual_dimensions "and same adapter:" $a.adapter
