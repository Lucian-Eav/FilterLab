param([Parameter(Mandatory=$true)][string]$Exe)
$ErrorActionPreference = 'Stop'
$classifier = (Resolve-Path -LiteralPath $Exe).Path
$expected = [ordered]@{ 'chelsea.jpg'='animal'; 'coffee.jpg'='food'; 'eiffel.jpg'='city'; 'everest.jpg'='nature'; 'astronaut.jpg'='portrait' }
foreach ($file in $expected.Keys) {
    $code = & $classifier (Join-Path $PSScriptRoot $file)
    if ($LASTEXITCODE -ne 0 -or $code -ne $expected[$file]) {
        throw "$file expected $($expected[$file]), received $code (exit $LASTEXITCODE)"
    }
    Write-Output "$file $code"
}
$scratch = New-Item -ItemType Directory (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
$unknown = Join-Path $scratch.FullName 'blank.png'
$isolated = Join-Path $scratch.FullName 'FilterLabScene.exe'
try {
    Add-Type -AssemblyName System.Drawing
    $bitmap = [Drawing.Bitmap]::new(260,260)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.Clear([Drawing.Color]::OrangeRed)
        $bitmap.Save($unknown,[Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
    $code = & $classifier $unknown
    if ($LASTEXITCODE -ne 0 -or $code -ne 'unknown') { throw 'Flat image was not rejected' }
    Copy-Item -LiteralPath $classifier -Destination $isolated
    $code = & $isolated (Join-Path $PSScriptRoot 'chelsea.jpg')
    if ($LASTEXITCODE -ne 5 -or $code -ne 'unknown') { throw 'Missing model did not report backend failure' }
    Write-Output 'Flat image and missing model checks passed.'
} finally {
    foreach ($file in @($unknown,$isolated)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    Remove-Item -LiteralPath $scratch.FullName
}
