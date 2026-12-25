$ErrorActionPreference='Stop'
if(!$env:GITHUB_ACTIONS -or $env:RUNNER_OS -ne 'Windows' -or $env:SIDE -notin @('G','L')){throw 'Disposable Windows runner only'}
$tool=$PSScriptRoot;$project=(Resolve-Path current).Path;$repoSource=(Resolve-Path derivative).Path
python "$tool/prepare.py" $project $repoSource $env:SIDE
if($LASTEXITCODE){throw 'Licensed sparse reconstruction mismatch'}
$game="$project/game";$tmp="$env:RUNNER_TEMP/cz-$env:SIDE";$art="$env:RUNNER_TEMP/cz-artifacts"
New-Item -ItemType Directory $tmp,$art | Out-Null
& $env:GODOT_EXE --headless --editor --path "$game" --import *> "$art/import.log"
if($LASTEXITCODE -or (Select-String "$art/import.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw 'Game model import failed'}
$exe="$tmp/Dvor.exe"
& $env:GODOT_EXE --headless --path "$game" --export-release "Windows PC" "$exe" *> "$art/export.log"
if($LASTEXITCODE -or !(Test-Path $exe) -or !(Test-Path "$tmp/Dvor.pck") -or (Select-String "$art/export.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw 'Actual Windows release export failed'}
$hashes=@{exe=(Get-FileHash $exe -Algorithm SHA256).Hash;pck=(Get-FileHash "$tmp/Dvor.pck" -Algorithm SHA256).Hash;side=$env:SIDE;source='official 664 + same isolated local render adapter; only GLB skin weights vary';producer='Harshit Prajapati / CharacterZone, CC BY 4.0';license='https://creativecommons.org/licenses/by/4.0/'}
$hashes|ConvertTo-Json|Set-Content "$art/export-receipt.json" -Encoding utf8
# WFP requires a canonical Windows path, not PowerShell's accepted mixed slashes.
$exe=(Get-Item -LiteralPath $exe -ErrorAction Stop).FullName
if($exe.Contains('/') -or ![IO.Path]::IsPathRooted($exe)){throw "Noncanonical firewall executable path: $exe"}
$rule='DVOR-CZ-Private-Runner-'+[Guid]::NewGuid().ToString()
New-NetFirewallRule -DisplayName $rule -Program "$exe" -Direction Outbound -Action Block -Profile Any | Out-Null
try{
 $env:APPDATA="$tmp/dvor-motion-qa/data";$env:LOCALAPPDATA="$tmp/dvor-motion-qa/local";New-Item -ItemType Directory $env:APPDATA,$env:LOCALAPPDATA|Out-Null
 $env:DVOR_REV='388e09b82457691e9031fb7a2f75eec62a5ade1c';$env:DVOR_CAPTURE='1';$env:DVOR_WORLD_STEP='1';$env:CZ_EXPECT_BONES='86'
 $cases=@('0.2.167.130','0.1.167.130','1.0.178.100','5.0.178.100','6.0.191.130','28.0.194.100')
 foreach($item in $cases){
  $ex,$grip,$cm,$kg=$item.Split('.');$env:DVOR_EX=$ex;$env:DVOR_GRIP=$grip;$env:DVOR_CM=$cm;$env:DVOR_KG=$kg
  $env:DVOR_CASE_OUT="$tmp/case-$item";New-Item -ItemType Directory $env:DVOR_CASE_OUT|Out-Null
  $env:DVOR_LABEL="Offline actual #664 career, native export, test-only CZ$env:SIDE";$log="$art/native-$item.log"
  $p=Start-Process -FilePath "$exe" -WorkingDirectory $tmp -ArgumentList @('--audio-driver','Dummy','--rendering-method','forward_plus','--rendering-driver','d3d12','--resolution','832x560','--fixed-fps','60','--log-file',('"{0}"' -f $log)) -PassThru
  if(!$p.WaitForExit(720000)){Stop-Process -Id $p.Id -Force;throw "Case timeout $item"}
  $p.Refresh();if(Test-Path $log){Get-Content $log -Tail 30|Write-Host}
  if($p.ExitCode -ne 0 -or !(Test-Path "$env:DVOR_CASE_OUT/case.json") -or (Select-String $log -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw "Actual native case failed $item exit=$($p.ExitCode)"}
  python "$tool/collect.py" "$env:DVOR_CASE_OUT" "$art/$item"
  if($LASTEXITCODE){throw "Frame or receipt validation failed ($item)"}
 }
}finally{Remove-NetFirewallRule -DisplayName $rule}
