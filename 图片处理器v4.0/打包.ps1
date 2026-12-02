param([switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
if (!$SkipBuild) {
    & (Join-Path $PSScriptRoot '构建.ps1')
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}
$built = Join-Path $PSScriptRoot 'build\Release\FilterLab.exe'
if (!(Test-Path -LiteralPath $built)) { throw '请先运行构建脚本。' }
Copy-Item -LiteralPath $built -Destination (Join-Path $PSScriptRoot 'FilterLab.exe') -Force
Copy-Item -LiteralPath 'tests\course-reference.tsv' -Destination 'assets\course-reference.tsv' -Force
New-Item -ItemType Directory -Path '临时保存' -Force | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Write-Package([string]$Name, [string[]]$Items) {
    $out = Join-Path $PSScriptRoot $Name
    $temp = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString() + '.partial')
    try {
        $archive = [IO.Compression.ZipFile]::Open($temp, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($item in $Items) {
                $file = Get-Item -LiteralPath (Join-Path $PSScriptRoot $item)
                $list = if ($file.PSIsContainer) { Get-ChildItem -LiteralPath $file.FullName -Recurse -File } else { $file }
                foreach ($entry in $list) {
                    $relative = $entry.FullName.Substring($PSScriptRoot.Length + 1).Replace('\','/')
                    [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$entry.FullName,$relative,[IO.Compression.CompressionLevel]::Optimal)
                }
            }
        } finally { $archive.Dispose() }
        Move-Item -LiteralPath $temp -Destination $out -Force
    } finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp } }
}
Write-Package 'FilterLab-4.0-Windows-x64.zip' @('FilterLab.exe','assets','使用说明.md','vendor\miniz\LICENSE','第三方说明.txt')
Write-Package 'FilterLab-4.0-Cpp-Source.zip' @('CMakeLists.txt','src','vendor','assets','tests','matlab','使用说明.md','构建.ps1','打包.ps1','第三方说明.txt')
