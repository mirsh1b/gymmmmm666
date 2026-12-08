param([Parameter(Mandatory=$true)][string]$Folder)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path $Folder).Path
$files = @(Get-Item (Join-Path $root 'Dvor.exe'), (Join-Path $root 'DvorServer.exe'))
if (-not $env:DVOR_SIGN_PFX) {
    Write-Warning 'Unsigned development build: Smart App Control may block it. A trusted publisher signing identity is required for distribution.'
} else {
    $sdk = Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Windows Kits\10\bin'
    $signTool = Get-ChildItem $sdk -Filter signtool.exe -Recurse |
        Where-Object { $_.FullName -match '\\x64\\signtool\.exe$' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $signTool) { throw 'Windows SDK SignTool was not found' }
    $pfx = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString() + '.pfx')
    try {
        [System.IO.File]::WriteAllBytes($pfx, [Convert]::FromBase64String($env:DVOR_SIGN_PFX))
        foreach ($file in $files) {
            & $signTool.FullName sign /fd SHA256 /td SHA256 /tr https://timestamp.digicert.com /f $pfx /p "$env:DVOR_SIGN_PASSWORD" $file.FullName
            if ($LASTEXITCODE -ne 0) { throw "Signing failed: $($file.Name)" }
            & $signTool.FullName verify /pa /v $file.FullName
            if ($LASTEXITCODE -ne 0) { throw "Signature verification failed: $($file.Name)" }
            if ((Get-AuthenticodeSignature $file.FullName).Status -ne 'Valid') { throw "Untrusted signature: $($file.Name)" }
        }
    } finally {
        Remove-Item $pfx -Force -ErrorAction SilentlyContinue
    }
}
$report = foreach ($file in $files) {
    $signature = Get-AuthenticodeSignature $file.FullName
    [pscustomobject]@{
        file = $file.Name
        signature = $signature.Status.ToString()
        publisher = if ($signature.SignerCertificate) { $signature.SignerCertificate.Subject } else { '' }
        sha256 = (Get-FileHash $file.FullName -Algorithm SHA256).Hash
    }
}
$report | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $root 'signatures.json')
$report | Format-Table -AutoSize
