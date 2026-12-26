param([Parameter(Mandatory=$true)][string]$Repo,[Parameter(Mandatory=$true)][string]$Proof,[Parameter(Mandatory=$true)][string]$Engine,[Parameter(Mandatory=$true)][string]$Out)
$ErrorActionPreference='Stop'
if($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_OS -ne 'Windows'){throw 'Only on a dedicated GitHub-hosted Windows runner.'}
$Repo=(Resolve-Path $Repo).Path; $Proof=(Resolve-Path $Proof).Path; $Engine=(Resolve-Path $Engine).Path
if((git -C $Repo rev-parse HEAD).Trim() -ne '388e09b82457691e9031fb7a2f75eec62a5ade1c'){throw 'Wrong game checkout'}
if(git -C $Repo status --porcelain --untracked-files=no){throw 'Game checkout not clean'}
New-Item $Out -ItemType Directory -Force | Out-Null
$env:RECORD_NOTICE_NATIVE='1';$game=Join-Path $Repo 'game';$hook='game/core/hud_status.gd';$helper='game/ui/record_notice_density.gd';$test=Join-Path $Proof 'record-native-witness.gd';$patch=Join-Path $Proof 'record-notice-only.patch'
if((Get-FileHash $patch -Algorithm SHA256).Hash -ne '34d45fdd9f6e62b924b96543588e1ef5ca0e36fa3e44a1ae5faf3147549c122f'){throw 'Not the reviewed, isolated record-notice patch'}
function Run-Engine([string[]]$argv,[string]$log,[int]$seconds){
 $psi=[Diagnostics.ProcessStartInfo]::new();$psi.FileName=$Engine;$psi.UseShellExecute=$false;$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
 foreach($item in $argv){[void]$psi.ArgumentList.Add($item)}
 $p=[Diagnostics.Process]::Start($psi);$stdout=$p.StandardOutput.ReadToEndAsync();$stderr=$p.StandardError.ReadToEndAsync()
 if(-not $p.WaitForExit($seconds*1000)){try{$p.Kill($true)}catch{};$p.WaitForExit();$stdout.Result+$stderr.Result | Set-Content -Encoding utf8 $log;throw "Timed out: $log"}
 $stdout.Result+$stderr.Result | Set-Content -Encoding utf8 $log
 if($p.ExitCode -ne 0){Get-Content $log -Tail 30;throw "Godot $($p.ExitCode): $log"}
}
$sideErrors = [Collections.Generic.List[string]]::new()
foreach($side in @('before','after')){
 if($side -eq 'after'){
  git -C $Repo apply --check $patch;if($LASTEXITCODE){throw 'Patch check failed'}
  git -C $Repo apply $patch;if($LASTEXITCODE){throw 'Patch apply failed'}
  $files=@(git -C $Repo diff --name-only);if($files.Count -ne 1 -or $files[0] -ne $hook -or (git -C $Repo hash-object $hook).Trim() -ne 'ce22697613015ebc4a63134af3ce6c75b0ad931d' -or (git -C $Repo hash-object $helper).Trim() -ne 'fbdc3613ca4e6be93f8c5996d27445aee1b4adaf'){throw 'Wrong record UI files'}
 }
 $env:RECORD_NOTICE_SIDE=$side;$env:DVOR_UI_AUDIT_OUT=Join-Path $Out $side;New-Item $env:DVOR_UI_AUDIT_OUT -ItemType Directory -Force|Out-Null
 $sandbox=Join-Path $env:RUNNER_TEMP "record-notice-probe/$side";$env:APPDATA=Join-Path $sandbox 'data';$env:LOCALAPPDATA=Join-Path $sandbox 'local';New-Item $env:APPDATA,$env:LOCALAPPDATA -ItemType Directory -Force|Out-Null
 if($side -eq 'before'){Run-Engine -argv @('--headless','--path',$game,'--import') -log (Join-Path $Out 'import.log') -seconds 180}
 try {
 Run-Engine -argv @('--path',$game,'--resolution','800x600','--audio-driver','Dummy','--rendering-method','forward_plus','--rendering-driver','d3d12','--disable-render-loop','--fixed-fps','60','--script',$test) -log (Join-Path $env:DVOR_UI_AUDIT_OUT 'native.log') -seconds 300
 $receipt=Get-Content (Join-Path $env:DVOR_UI_AUDIT_OUT 'record-receipt.json') -Raw|ConvertFrom-Json
 if(-not $receipt.native -or $receipt.os -ne 'Windows' -or $receipt.driver -ne 'd3d12' -or $receipt.bad -ne 0 -or $receipt.images.Count -ne 3){throw "Not the three real 800 x 600 Windows originals for $side"}
 foreach($img in $receipt.images){if($img.width -ne 800 -or $img.height -ne 600){throw 'Wrong actual client size'};$target=Join-Path $env:DVOR_UI_AUDIT_OUT $img.file;if((Get-FileHash $target -Algorithm SHA256).Hash -ne $img.sha256){throw 'Original PNG digest mismatch'}}
 Get-Content (Join-Path $env:DVOR_UI_AUDIT_OUT 'native.log') | Select-String 'RECORD'
 } catch {
  $sideErrors.Add("$side : $($_.Exception.Message)");Write-Warning $sideErrors[$sideErrors.Count-1]
 }
}
if($sideErrors.Count -gt 0){throw ($sideErrors -join '; ')}
