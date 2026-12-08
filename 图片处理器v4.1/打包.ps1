param([switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
$rootDir = $PSScriptRoot
if (!$SkipBuild) {
    & (Join-Path $rootDir '构建.ps1') -Verify
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$destDir = New-Item -Force -ItemType Directory -Path (Join-Path $rootDir 'dist')

function Write-Zip([string]$Name, [string[]]$Items, [switch]$WithExe) {
    $temporary = Join-Path $destDir.FullName ([guid]::NewGuid().ToString() + '.tmp')
    try {
        $archive = [IO.Compression.ZipFile]::Open($temporary, 'Create')
        try {
            foreach ($item in $Items) {
                $entry = Get-Item -LiteralPath (Join-Path $rootDir $item)
                $files = if ($entry.PSIsContainer) { Get-ChildItem -LiteralPath $entry.FullName -Recurse -File } else { $entry }
                foreach ($file in $files | Sort-Object FullName) {
                    $relative = $file.FullName.Substring($rootDir.Length + 1).Replace('\','/')
                    if ($relative -in @('assets/course-original.mat','assets/course-original-reference.tsv')) { continue }
                    if ($relative -match '(^|/)(__pycache__|node_modules|build|\.graphflow|\.git)(/|$)|\.(pyc|obj|partial|tmp)$') { continue }
                    [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, $relative, 'Optimal')
                }
            }
            if ($WithExe) {
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $rootDir 'build/Release/FilterLab.exe'), 'FilterLab.exe', 'Optimal')
            }
        } finally { $archive.Dispose() }
        Move-Item -LiteralPath $temporary -Destination (Join-Path $destDir.FullName $Name) -Force
    } finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary } }
}

$notices = @('LICENSE','THIRD-PARTY.md','使用说明.md')
Write-Zip 'FilterLab-4.2-Windows-x64.zip' ($notices + @('assets','vendor/miniz/LICENSE','examples/moire/input.png','examples/beads/input.png')) -WithExe
Write-Zip 'FilterLab-4.2-Cpp-Source.zip' ($notices + @('README.md','CMakeLists.txt','构建.ps1','打包.ps1','src','vendor','tests','tools','matlab','assets','docs','examples'))
Write-Zip 'FilterLab-4.2-Examples.zip' @('LICENSE','examples')
