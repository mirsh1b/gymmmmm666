# Runs only on a fresh isolated GitHub Windows runner. No actual updater/helper
# or server is built/provided; firewall rules apply only to two temporary EXEs.
$ErrorActionPreference='Stop'
$tool=$PSScriptRoot; $review=$env:CLUB_REVIEW_SIDE
if (!$env:GITHUB_ACTIONS -or $env:RUNNER_OS -ne 'Windows' -or $review -notin @('baseline','candidate')) {throw 'Disposable Windows runner required'}
$repo=(Resolve-Path $(if($review -eq 'baseline'){'baseline'}else{'harness'})).Path
python "$tool/pin.py" "$repo" "$review"
if($LASTEXITCODE) {throw 'Pinned game content mismatch'}
$env:CLUB_REVIEW_SHA=(git -C "$repo" rev-parse HEAD)
$src=Join-Path $repo 'game';$temp=Join-Path $env:RUNNER_TEMP 'club-isolated'
$art=Join-Path $env:RUNNER_TEMP 'club-artifacts'
New-Item -ItemType Directory -Path $temp,$art | Out-Null
$staged=Join-Path $temp 'staged'
python "$tool/prepare.py" $src $staged
if($LASTEXITCODE){throw 'Staging failed'}
$env:GODOT_SILENCE_ROOT_WARNING='1'
$renderer=@('--rendering-method','forward_plus','--rendering-driver','vulkan')
$chrome=@("${env:ProgramFiles}\Google\Chrome\Application","${env:ProgramFiles(x86)}\Google\Chrome\Application")|Where-Object {Test-Path $_}
$icd=($chrome|ForEach-Object {Get-ChildItem $_ -Filter 'vk_swiftshader_icd.json' -Recurse -ErrorAction SilentlyContinue}|Select-Object -First 1)
if($icd){$env:VK_DRIVER_FILES=$icd.FullName;$env:VK_ICD_FILENAMES=$icd.FullName}
$rules=@()
try {
	foreach ($stage in @('production','simulator')) {
		$source=if($stage -eq 'production'){$src}else{$staged}
		$out=Join-Path $temp $stage;New-Item -ItemType Directory -Path $out|Out-Null
		& $env:GODOT_EXE --headless --editor --path "$source" --import *> "$out/import.log"
		if($LASTEXITCODE -or (Select-String "$out/import.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw "Import failed: $stage"}
		$exe=Join-Path $out 'Dvor.exe'
		& $env:GODOT_EXE --headless --path "$source" --export-release 'Windows PC' "$exe" *> "$out/export.log"
		if($LASTEXITCODE -or !(Test-Path $exe) -or !(Test-Path "$out/Dvor.pck") -or (Select-String "$out/export.log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:')){throw "Export failed: $stage"}
		$rule='DVOR-Temp-'+[Guid]::NewGuid().ToString()
		New-NetFirewallRule -DisplayName $rule -Program "$exe" -Direction Outbound -Action Block -Profile Any|Out-Null
		$rules+=$rule
		if($icd -and (Test-Path (Join-Path $icd.DirectoryName 'vulkan-1.dll'))){Copy-Item (Join-Path $icd.DirectoryName 'vulkan-1.dll') "$out/vulkan-1.dll"}
		if(Test-Path "$out/DvorUpdater.exe"){throw 'No helper permitted'}
		if($stage -eq 'production'){
			$cold=Join-Path $temp 'cold'
			$env:CLUB_REVIEW_BOOT_BADGE=Join-Path $src 'ui/entrance/boot_badge.png'
			python "$tool/cold.py" "$exe" "$cold" @renderer
			if($LASTEXITCODE) {throw 'Cold unmodified export failed'}
			$dst=Join-Path $art 'cold';New-Item -ItemType Directory $dst|Out-Null
			Copy-Item "$cold/*.png","$cold/cold.json","$cold/engine.log" $dst
		} else {
			$origData=$env:APPDATA;$origLocal=$env:LOCALAPPDATA
			$caseFailures=@()
			python "$tool/runner_display.py" prepare
			if($LASTEXITCODE){throw 'Could not enumerate CI display modes'}
			try{
				$env:APPDATA=Join-Path $temp 'private-profile';$env:LOCALAPPDATA=$env:APPDATA;New-Item -ItemType Directory $env:APPDATA|Out-Null
				foreach($size in @('526x360','1280x720','1920x1080')){
					foreach($result in @('offline','handoff')){
						try{
						$env:CLUB_REVIEW_SIZE=$size;$env:CLUB_REVIEW_RESULT=$result
						$env:CLUB_REVIEW_OUT=Join-Path $art "$size-$result";New-Item -ItemType Directory $env:CLUB_REVIEW_OUT|Out-Null
						$log=Join-Path $env:CLUB_REVIEW_OUT 'engine.log'
						$arg=@('--audio-driver','Dummy','--log-file',('"{0}"' -f $log))+ $renderer
						$p=Start-Process -FilePath $exe -ArgumentList $arg -PassThru
						if(!$p.WaitForExit(90000)){Stop-Process -Id $p.Id -Force;throw 'Window capture timed out'}
						$p.Refresh()
						if(Test-Path $log){Get-Content -Encoding utf8 -LiteralPath $log | Select-Object -Last 60 | Write-Host}
						$receipt=Join-Path $env:CLUB_REVIEW_OUT 'witness.json'
						if($p.ExitCode -ne 0 -or !(Test-Path -LiteralPath $receipt)){throw "Gate failed: $size/$result exit=$($p.ExitCode) receipt=$(Test-Path -LiteralPath $receipt)"}
						$w=Get-Content -Encoding utf8 -Raw -LiteralPath $receipt | ConvertFrom-Json
						$count=if($result -eq 'handoff'){1}else{0}
						if(!$w.inherited_gate -or $w.helper_requests -ne $count -or @($w.screens.PSObject.Properties).Count -ne 3){throw 'Receipt contradicted real gate outcome'}
						Write-Host "CLUB_OBSERVED $review $size $result helper-requests=$($w.helper_requests)"
						if(Select-String "$log" -Pattern 'SCRIPT ERROR:|SHADER ERROR:|^ERROR:'){throw 'Runtime error'}
						}catch{
							$caseFailures+="$size/$result : $_"
							Write-Host "CLUB_CASE_FAILED $size/$result : $_"
						}
					}
				}
				if($caseFailures.Count){throw ("Exact native cases failed: " + ($caseFailures -join '; '))}
			}finally{$env:APPDATA=$origData;$env:LOCALAPPDATA=$origLocal;python "$tool/runner_display.py" restore}
		}
	}
} finally {
	foreach($rule in $rules){Remove-NetFirewallRule -DisplayName $rule}
}
