param([string]$Image,[string]$Request,[string]$Response)
$ErrorActionPreference = 'Stop'
$inputData = Get-Content -LiteralPath $Request -Raw -Encoding UTF8 | ConvertFrom-Json
Copy-Item -LiteralPath $Image -Destination (Join-Path $PSScriptRoot 'captured.png') -Force
Copy-Item -LiteralPath $Request -Destination (Join-Path $PSScriptRoot 'captured.json') -Force
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'job-path.txt'),[IO.Path]::GetDirectoryName($Request))
if ($inputData.prompt -eq 'slow') { Start-Sleep -Seconds 30 }
$result = @{ok=$true; action='discuss'; reply=('Seen: ' + $inputData.prompt); preset=0; strength=0; ev=0}
if ($inputData.prompt -eq 'preview') {
    $result.action='preview'; $result.preset=20; $result.strength=61; $result.ev=-0.29
}
if ($inputData.prompt -eq 'out-of-range') { $result.action='preview'; $result.preset=21 }
if ($inputData.prompt -eq 'fail') { $result.ok=$false; $result.reply='Local model unavailable' }
[IO.File]::WriteAllText($Response,($result | ConvertTo-Json -Compress),[Text.UTF8Encoding]::new($false))
if (-not $result.ok) { exit 1 }
