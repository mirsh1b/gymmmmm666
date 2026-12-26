$ErrorActionPreference='Stop'
if($env:RUNNER_OS -ne 'Windows' -or ([int]$env:LANE -notin 1..6)){throw 'Disposable Windows runner only'}
$tool=$PSScriptRoot;$project=(Resolve-Path current).Path;$repoSource=(Resolve-Path derivative).Path;$sources=(Resolve-Path previous).Path
python "$tool/prepare.py" $project $repoSource $sources
if($LASTEXITCODE){throw 'Exact source or derivative reconstruction mismatch'}
# Only the separately reviewed four-file presentation patch, after exact X2 materialization.
$probe=(Get-Item "$tool/id20-v12.patch").FullName
if((Get-FileHash -LiteralPath $probe -Algorithm SHA256).Hash -ne '0EAC7A6F215E8948E3661C23CFB161A62982E8CB8915290E758B6AF45993796B'){throw 'Unexpected ID20 calibration patch'}
git -C "$project" apply --check "$probe"
if($LASTEXITCODE){throw 'ID20 patch differs from frozen X2'}
git -C "$project" apply "$probe"
if($LASTEXITCODE){throw 'Could not stage ID20 patch in disposable checkout'}
$expected=@{'athlete.gd'='e0bf9521d63eb2b51ed06375a6cf375c4b98fa8fa6dc9cbe0517a33a3519f1e8';'body_model.gd'='ac330845981cb5db6190c9d9e24c3a06513220655698b50c5b7634f1f6d77728';'body_pose_solver.gd'='1d716e617500c0f6df10f4b2dc8ab709b5223ebe73b519cf758281dd21a4884d';'athlete_modules/cz_flag_grip.gd'='f226132e723169c8dec469a70e7c96eaeb9e82eba756fde7335ab011e66800d5'}
foreach($f in $expected.Keys){if((Get-FileHash -LiteralPath "$project/game/$f" -Algorithm SHA256).Hash -ne $expected[$f]){throw "Wrong V12 source: $f"}}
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
$hashes=@{exe=(Get-FileHash $exe -Algorithm SHA256).Hash;pck=(Get-FileHash "$tmp/Dvor.pck" -Algorithm SHA256).Hash;lane=$env:LANE;source_revision=$rev;variant='ID20 V12 visual-only';variant_sha256='0eac7a6f215e8948e3661c23cfb161a62982e8cb8915290e758b6af45993796b';source='official 664 + selected researched X2 presentation, actual single game actor without diagnostic replacement';producer='Harshit Prajapati / CharacterZone, CC BY 4.0';license='https://creativecommons.org/licenses/by/4.0/'}
$hashes|ConvertTo-Json|Set-Content "$art/export-receipt.json" -Encoding utf8
$exe=(Get-Item -LiteralPath $exe -ErrorAction Stop).FullName
if($exe.Contains('/') -or ![IO.Path]::IsPathRooted($exe)){throw "Noncanonical firewall executable path: $exe"}
$rule='DVOR-CZ-X2-Offline-'+[Guid]::NewGuid().ToString()
New-NetFirewallRule -DisplayName $rule -Program "$exe" -Direction Outbound -Action Block -Profile Any | Out-Null
$failures=@()
try{
 $env:APPDATA="$tmp/dvor-motion-qa/data";$env:LOCALAPPDATA="$tmp/dvor-motion-qa/local";New-Item -ItemType Directory $env:APPDATA,$env:LOCALAPPDATA|Out-Null
 $env:DVOR_REV=$rev;$env:DVOR_CAPTURE='1';$env:DVOR_WORLD_STEP='1';$env:CZ_EXPECT_BONES='100'
 if($env:LANE -notin @('1','2')){throw 'Only the two private review camera sides are expected'}
 $env:DVOR_FLAG_REVIEW_CAMERA=$env:LANE
 $cases=@('20.0.191.100.41')
 foreach($item in $cases){
  $ex,$grip,$cm,$kg,$morph=$item.Split('.');$env:DVOR_EX=$ex;$env:DVOR_GRIP=$grip;$env:DVOR_CM=$cm;$env:DVOR_KG=$kg;$env:CZ_EXPECT_MORPHS=$morph
  $env:DVOR_CASE_OUT="$tmp/case-$item";New-Item -ItemType Directory $env:DVOR_CASE_OUT|Out-Null
  $env:DVOR_LABEL="Offline actual integrated X2 with ID20 V12 grip, 100 visual supports and $morph native shapes";$log="$art/native-$item.log"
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
