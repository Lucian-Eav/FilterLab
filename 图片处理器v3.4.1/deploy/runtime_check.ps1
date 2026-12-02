#requires -Version 5.1
<#
.SYNOPSIS
    在当前 Windows x64 桌面验收 FilterLab 独立程序，每轮单独保存证据。
.EXAMPLE
    .\runtime_check.ps1 -ExePath 'C:\Program Files\FilterLab\application\FilterLab.exe'
.EXAMPLE
    .\runtime_check.ps1 -OutputRoot 'D:\验收记录' -TimeoutSeconds 900
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$ExePath,
    [ValidateNotNullOrEmpty()][string]$OutputRoot = (Join-Path $env:LOCALAPPDATA 'FilterLab\acceptance'),
    [ValidateRange(1, 7200)][int]$TimeoutSeconds = 600
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Require-File([string]$Path) {
    if (-not [IO.File]::Exists($Path) -or ([IO.FileInfo]$Path).Length -eq 0) { throw "文件缺失或为空：$Path" }
}

function Assert-X64Exe([string]$Path) {
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($Path))
    try {
        if ($reader.BaseStream.Length -lt 64 -or $reader.ReadUInt16() -ne 0x5A4D) { throw '文件没有有效的 Windows EXE 标头。' }
        $reader.BaseStream.Position = 60
        $pe = $reader.ReadInt32()
        if ($pe -lt 64 -or $pe -gt $reader.BaseStream.Length - 26) { throw 'EXE 标头已损坏。' }
        $reader.BaseStream.Position = $pe
        if ($reader.ReadUInt32() -ne 0x4550) { throw 'EXE 缺少 PE 标记。' }
        $machine = $reader.ReadUInt16()
        $reader.BaseStream.Position = $pe + 24
        if ($machine -ne 0x8664 -or $reader.ReadUInt16() -ne 0x20B) {
            throw ('需要 Windows x64 独立构建，当前 PE 机器码为 0x{0:X4}。请检查是否选择了旧版启动器。' -f $machine)
        }
    } finally { $reader.Dispose() }
}

function Assert-Png([string]$Path, [int]$Width = 0, [int]$Height = 0) {
    Require-File $Path
    $stream = [IO.File]::OpenRead($Path)
    try {
        $image = [Drawing.Image]::FromStream($stream, $false, $true)
        try {
            if ($image.RawFormat.Guid -ne [Drawing.Imaging.ImageFormat]::Png.Guid -or $image.Width -lt 2 -or $image.Height -lt 2) { throw '需要可解码的 PNG 图像。' }
            if ($Width -gt 0 -and ($image.Width -ne $Width -or $image.Height -ne $Height)) {
                throw "照片尺寸应为 $Width × $Height，实际为 $($image.Width) × $($image.Height)。"
            }
        } finally { $image.Dispose() }
    } catch { throw "图像校验失败：$Path。$($_.Exception.Message)" }
    finally { $stream.Dispose() }
}

function Invoke-SelfTest([string]$Exe, [string]$Run, [string]$Smoke, [string]$UserData) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $Exe
    $info.Arguments = '--self-test'
    $info.WorkingDirectory = [IO.Path]::GetDirectoryName($Exe)
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    # Only the child sees these settings. Exercise the switch itself.
    foreach ($key in 'FILTERLAB_SELF_TEST','FILTERLAB_PACKAGED','FILTERLAB_READY_FILE','FILTERLAB_DIALOG_TEST','FILTERLAB_UI_TEST','FILTERLAB_OPEN_FILE') {
        $info.EnvironmentVariables.Remove($key)
    }
    $info.EnvironmentVariables['FILTERLAB_TEST_OUTPUT'] = $Smoke
    $info.EnvironmentVariables['FILTERLAB_USER_DATA'] = $UserData
    $out = [IO.File]::Create((Join-Path $Run 'stdout.log'))
    $err = [IO.File]::Create((Join-Path $Run 'stderr.log'))
    $process = [Diagnostics.Process]::new()
    try {
        $process.StartInfo = $info
        if (-not $process.Start()) { throw '无法启动程序。' }
        $stdoutCopy = $process.StandardOutput.BaseStream.CopyToAsync($out)
        $stderrCopy = $process.StandardError.BaseStream.CopyToAsync($err)
        if (-not $process.WaitForExit(1000 * $TimeoutSeconds)) {
            & "$env:SystemRoot\System32\taskkill.exe" /PID $process.Id /T /F | Out-Null
            if (-not $process.WaitForExit(5000)) { throw "等待 $TimeoutSeconds 秒超时，进程 $($process.Id) 尚未退出。请结束该进程并查看日志。" }
            throw "等待 $TimeoutSeconds 秒超时，已终止本轮程序。请检查 Runtime 版本、错误对话框和日志。"
        }
        if (-not [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($stdoutCopy, $stderrCopy), 5000)) {
            throw '主进程已退出，仍有子进程占用日志输出。请确认选择了独立构建。'
        }
        return $process.ExitCode
    } finally {
        $process.Dispose()
        $out.Dispose()
        $err.Dispose()
    }
}

$record = [ordered]@{
    Status = 'FAIL'; StartedUtc = [DateTime]::UtcNow.ToString('o'); Computer = $env:COMPUTERNAME
    Exe = $ExePath; Sha256 = $null; TimeoutSeconds = $TimeoutSeconds; ExitCode = $null
    Deployed = $null; MatlabVersion = $null; MatlabExeOnPath = [bool](Get-Command matlab.exe -CommandType Application -ErrorAction SilentlyContinue)
    Report = $null; Photo = $null; Screenshot = $null; Error = $null
}
$run = $null
try {
    $root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputRoot)
    $runName = '{0}-{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), [guid]::NewGuid().ToString('N')
    $run = Join-Path $root $runName
    [void][IO.Directory]::CreateDirectory($root)
    [void](New-Item -ItemType Directory -Path $run -ErrorAction Stop)
    $smoke = Join-Path $run 'smoke'
    $userData = Join-Path $run 'userdata'
    Write-Host "本轮证据目录：$run"
    if (-not [Environment]::Is64BitOperatingSystem) { throw '目标系统需要 64 位 Windows。' }
    if (-not $ExePath) {
        $ExePath = Join-Path $PSScriptRoot 'FilterLab.exe'
        if (-not [IO.File]::Exists($ExePath) -and [IO.File]::Exists((Join-Path $PSScriptRoot 'application\FilterLab.exe'))) {
            $ExePath = Join-Path $PSScriptRoot 'application\FilterLab.exe'
        }
    }
    $exe = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ExePath)
    $record.Exe = $exe
    if (-not [IO.File]::Exists($exe)) { throw "找不到 $exe。请先安装应用，或用 -ExePath 指向已构建的 FilterLab.exe。" }
    if ([IO.Path]::GetFileName($exe) -ine 'FilterLab.exe') { throw '请选择安装或构建目录中的 FilterLab.exe。' }
    Assert-X64Exe $exe
    $record.Sha256 = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    Write-Host "正在执行：`"$exe`" --self-test（最长 $TimeoutSeconds 秒）"
    $record.ExitCode = Invoke-SelfTest $exe $run $smoke $userData
    if ($record.ExitCode -ne 0) { throw "程序退出码 $($record.ExitCode)。请查看 stdout.log、stderr.log，并确认已安装与构建匹配的 x64 MATLAB Runtime。" }

    $marker = Join-Path $smoke 'PASS.txt'
    Require-File $marker
    $lines = [IO.File]::ReadAllLines($marker, [Text.Encoding]::UTF8)
    if (-not ($lines -ccontains 'FILTERLAB_EXE_SMOKE_PASS')) { throw '缺少程序自测完成标记。' }
    $expected = [ordered]@{ AppVersion='3.4.1'; BeadPattern='1'; PaperScan='1'; BatchThumbs='1'; PrintCard='1'; Workspaces='5'; ExtendedTools='9'; Dehaze='1'; Barrier='1'; SpatialIdentity='1'; Deployed='1'; Packaged='1'; DraftRestore='1'; HomeAssets='1'; Sampling='1'; Polyphase='1' }
    foreach ($key in $expected.Keys) {
        $entries = @($lines | Where-Object { $_.StartsWith("$key=", [StringComparison]::Ordinal) })
        if ($entries.Count -ne 1 -or $entries[0] -cne "$key=$($expected[$key])") { throw "自测证据需要唯一的 $key=$($expected[$key])。请核对独立构建版本。" }
    }
    $record.Deployed = 1
    $link = Join-Path ([IO.Path]::GetDirectoryName($exe)) 'FilterLab-project.txt'
    if ([IO.File]::Exists($link) -and -not $env:FILTERLAB_PROJECT_DIR) {
        $expectedFolder = Join-Path ([IO.File]::ReadAllText($link).Trim()) '临时保存'
        $actualFolder = [IO.File]::ReadAllText((Join-Path $smoke 'default-draft-folder.txt')).Trim()
        if ($actualFolder -ne $expectedFolder) { throw "本机草稿项目路径不一致：$actualFolder" }
        $record['DraftFolder'] = $actualFolder
    }
    $versionLine = @($lines | Where-Object { $_ -cmatch '^MATLAB=.+' })
    if ($versionLine.Count -ne 1) { throw '缺少唯一的 MATLAB 版本记录。' }
    $record.MatlabVersion = $versionLine[0].Substring(7)
    Add-Type -AssemblyName System.Drawing
    $photo = Join-Path $smoke 'photo-export.png'
    $capture = Join-Path $smoke 'packaged-workspace.png'
    Assert-Png $photo 120 80
    Assert-Png (Join-Path $smoke 'spatial-export.png') 120 80
    Assert-Png (Join-Path $smoke 'dehaze-export.png') 120 80
    Assert-Png (Join-Path $smoke 'extended-dehaze.png')
    Assert-Png (Join-Path $smoke 'sampling-barrier.png')
    Assert-Png (Join-Path $smoke 'scan-page.png')
    Assert-Png (Join-Path $smoke 'studio-home.png')
    Assert-Png (Join-Path $smoke 'restored-draft.png')
    Assert-Png $capture
    Require-File (Join-Path $smoke 'smoke-results.mat')
    $record.Photo = $photo
    $record.Screenshot = $capture

    $pointer = Join-Path $smoke 'report-path.txt'
    Require-File $pointer
    $report = [IO.File]::ReadAllText($pointer, [Text.Encoding]::UTF8).Trim()
    if (-not [IO.Path]::IsPathRooted($report) -or $report -match '[\r\n]') { throw '报告指针应为本轮报告的单行绝对路径。' }
    if ([IO.Directory]::Exists($report)) { $report = Join-Path $report 'report.html' }
    $report = [IO.Path]::GetFullPath($report)
    $dir = [IO.Path]::GetDirectoryName($report)
    $reportRoot = Join-Path $userData 'output'
    if ([IO.Path]::GetFileName($report) -ine 'report.html' -or [IO.Path]::GetDirectoryName($dir) -ine $reportRoot) {
        throw "报告指针未指向本轮的 userdata\output\<实验目录>\report.html：$report"
    }
    Require-File $report
    $html = [IO.File]::ReadAllText($report, [Text.Encoding]::UTF8)
    foreach ($name in '01-input.png','02-frequency.png','03-step.png','04-clean.png','05-shape.png','06-noise.png') {
        if (-not $html.Contains(('src="{0}"' -f $name))) { throw "报告缺少插图引用：$name" }
        Assert-Png (Join-Path $dir $name)
    }
    foreach ($name in 'results.mat','answers.md','reproduce.m','original_design.m') { Require-File (Join-Path $dir $name) }
    $record.Report = $report
    $record.Status = 'PASS'
} catch {
    $record.Error = $_.Exception.Message
    [Console]::Error.WriteLine("验收失败：$($record.Error)")
} finally {
    $record['FinishedUtc'] = [DateTime]::UtcNow.ToString('o')
    if ($run -and [IO.Directory]::Exists($run)) {
        $receipt = Join-Path $run 'check.json'
        try {
            [IO.File]::WriteAllText($receipt, ($record | ConvertTo-Json -Depth 3), [Text.UTF8Encoding]::new($false))
            Write-Host "验收记录：$receipt"
        } catch {
            $record.Status = 'FAIL'
            [Console]::Error.WriteLine("写入验收记录失败：$($_.Exception.Message)")
        }
    }
}
if ($record.Status -ne 'PASS') { exit 1 }
Write-Host "当前机器自测通过，Deployed=1。报告：$($record.Report)"
Write-Host '如要验证仅安装 Runtime 的环境，请在对应目标机运行本脚本并保留本轮目录。'
exit 0
