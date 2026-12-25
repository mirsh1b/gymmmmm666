$ErrorActionPreference='Stop'
if($env:RUNNER_OS -ne 'Windows' -or ([int]$env:LANE -notin 1..6)){throw 'Disposable Windows runner only'}
$tool=$PSScriptRoot;$project=(Resolve-Path current).Path;$repoSource=(Resolve-Path derivative).Path;$sources=(Resolve-Path previous).Path
python "$tool/prepare.py" $project $repoSource $sources
if($LASTEXITCODE){throw 'Exact source or derivative reconstruction mismatch'}
$game="$project/game";$tmp="$env:RUNNER_TEMP/cz-X2-lane-$env:LANE";$art="$env:RUNNER_TEMP/cz-X2-artifacts"
New-Item -ItemType Directory $tmp,$art | Out-Null
& $env:GODOT_EXE --headless --editor --path "$game" --import *> "$art/import.log"
if($LASTEXITCODE -or (Select-String "$art/import.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw 'Import/parse failure'}
& $env:GODOT_EXE --headless --path "$game" --script "$tool/pack.gd" -- "$tool/derived-regional-field.czft" res://assets/cz_athlete/tissue_fields_q5_472.res *> "$art/region-pack.log"
if($LASTEXITCODE -or (Select-String "$art/region-pack.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw 'Could not pack signed native deformation data'}
& $env:GODOT_EXE --headless --path "$game" --script "$tool/fingerprint.gd" -- "$art/native-fingerprint.json" *> "$art/native-fingerprint.log"
if($LASTEXITCODE -or (Select-String "$art/native-fingerprint.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw 'Packed content verification failed'}
$got=Get-Content "$art/native-fingerprint.json" -Raw|ConvertFrom-Json;$want=Get-Content "$tool/expected-native.json" -Raw|ConvertFrom-Json
if($got.semantic -ne $want.semantic -or $got.base -ne $want.base -or $got.names.Count -ne 32){throw 'Independently compiled Windows resource did not match all expected native vertices, normals, slot words, names, original/import signature'}
$exe="$tmp/Dvor.exe"
& $env:GODOT_EXE --headless --path "$game" --export-release "Windows PC" "$exe" *> "$art/export.log"
if($LASTEXITCODE -or !(Test-Path $exe) -or !(Test-Path "$tmp/Dvor.pck") -or (Select-String "$art/export.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw 'Genuine Windows release-configuration export failed'}
$rev='07d9f37ff6d1f164beef4c78ead4ff2c1cb7b2a3'
$hashes=@{exe=(Get-FileHash $exe -Algorithm SHA256).Hash;pck=(Get-FileHash "$tmp/Dvor.pck" -Algorithm SHA256).Hash;lane=$env:LANE;source_revision=$rev;source='official 664 + selected researched X2 presentation, actual single game actor without diagnostic replacement';producer='Harshit Prajapati / CharacterZone, CC BY 4.0';license='https://creativecommons.org/licenses/by/4.0/'}
$hashes|ConvertTo-Json|Set-Content "$art/export-receipt.json" -Encoding utf8
$exe=(Get-Item -LiteralPath $exe -ErrorAction Stop).FullName
if($exe.Contains('/') -or ![IO.Path]::IsPathRooted($exe)){throw "Noncanonical firewall executable path: $exe"}
$rule='DVOR-CZ-X2-Offline-'+[Guid]::NewGuid().ToString()
New-NetFirewallRule -DisplayName $rule -Program "$exe" -Direction Outbound -Action Block -Profile Any | Out-Null
$failures=@()
try{
 $env:APPDATA="$tmp/dvor-motion-qa/data";$env:LOCALAPPDATA="$tmp/dvor-motion-qa/local";New-Item -ItemType Directory $env:APPDATA,$env:LOCALAPPDATA|Out-Null
 $env:DVOR_REV=$rev;$env:DVOR_CAPTURE='1';$env:DVOR_WORLD_STEP='1';$env:CZ_EXPECT_BONES='100'
 $routes=Get-Content "$tool/routes.json" -Raw|ConvertFrom-Json;$cases=$routes.PSObject.Properties[$env:LANE].Value
 if($cases.Count -lt 5){throw 'Missing expected test cases'}
 foreach($item in $cases){
  $ex,$grip,$cm,$kg,$morph=$item.Split('.');$env:DVOR_EX=$ex;$env:DVOR_GRIP=$grip;$env:DVOR_CM=$cm;$env:DVOR_KG=$kg;$env:CZ_EXPECT_MORPHS=$morph
  $env:DVOR_CASE_OUT="$tmp/case-$item";New-Item -ItemType Directory $env:DVOR_CASE_OUT|Out-Null
  $env:DVOR_LABEL="Offline actual integrated X2, 100 visual supports and $morph native shapes";$log="$art/native-$item.log"
  try{
   $argv=@('--audio-driver','Dummy','--rendering-method','forward_plus','--rendering-driver','d3d12','--resolution','832x560','--fixed-fps','60','--log-file',('"{0}"' -f $log))
   if($morph -eq '41'){$argv+=@('--','--cz-region-tissue')}
   $p=Start-Process -FilePath "$exe" -WorkingDirectory $tmp -ArgumentList $argv -PassThru
   if(!$p.WaitForExit(720000)){Stop-Process -Id $p.Id -Force;throw "Case timeout $item"}
   $p.Refresh();if(Test-Path $log){Get-Content $log -Tail 4|Write-Host}
   if($p.ExitCode -ne 0 -or !(Test-Path "$env:DVOR_CASE_OUT/case.json") -or (Select-String $log -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw "Actual native case failed $item exit=$($p.ExitCode)"}
   python "$tool/collect.py" "$env:DVOR_CASE_OUT" "$art/$item"
   if($LASTEXITCODE){throw "Frame/actor/receipt validation failed $item"}
  }catch{
   $failures+=("$item : "+$_.Exception.Message);Write-Warning $failures[-1];$ev="$art/failure-$item";New-Item -ItemType Directory $ev -Force|Out-Null
   if(Test-Path "$env:DVOR_CASE_OUT/case.json"){Copy-Item "$env:DVOR_CASE_OUT/case.json" $ev}
   $pics=@(Get-ChildItem "$env:DVOR_CASE_OUT" -Filter 'frame-*.png'|Sort-Object Name);if($pics.Count){Copy-Item $pics[0].FullName $ev;Copy-Item $pics[-1].FullName $ev -Force}
  }
 }
}finally{Remove-NetFirewallRule -DisplayName $rule}
if($failures.Count){$failures|Set-Content "$art/failed-cases.txt" -Encoding utf8;throw ($failures -join '; ')}
