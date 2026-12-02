param([switch]$Verify)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$cmake = (Get-Command cmake -ErrorAction SilentlyContinue).Source
if (!$cmake) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $install = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    $cmake = Join-Path $install 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
}
& $cmake -S . -B build -G 'Visual Studio 17 2022' -A x64
if ($LASTEXITCODE) { exit $LASTEXITCODE }
& $cmake --build build --config Release --parallel 4
if ($LASTEXITCODE) { exit $LASTEXITCODE }
if ($Verify) {
    $receipt = Join-Path $PSScriptRoot 'build\verification'
    $app = Join-Path $PSScriptRoot 'build\Release\FilterLab.exe'
    $proc = Start-Process -FilePath $app -ArgumentList ('--verify "{0}"' -f $receipt) -PassThru -Wait -WindowStyle Hidden
    Get-Content -LiteralPath (Join-Path $receipt 'summary.txt') -Encoding UTF8
    exit $proc.ExitCode
}
