[CmdletBinding()]
param(
    [ValidateSet('auto', 'cpu')][string]$Backend = 'auto',
    [switch]$Stop
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Ensure-LocalVision.ps1')
if ($Stop) { Stop-FilterLabVision; Write-Host '本地视觉服务已停止。'; return }
if (![Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -eq 'ARM64') {
    throw '此安装程序需要 Windows x64。'
}

function Test-VisionAsset($File, $Spec) {
    [IO.File]::Exists($File) -and (Get-Item -LiteralPath $File).Length -eq $Spec.size -and
        (Get-FileHash -Algorithm SHA256 -LiteralPath $File).Hash -ieq $Spec.sha256
}

function Get-CurlRoutes([uri]$Url) {
    # curl.exe respects HTTPS_PROXY. It does not automatically use the Windows proxy.
    $systemProxy = [Net.WebRequest]::DefaultWebProxy.GetProxy($Url)
    $routes = @('default')
    if ($systemProxy -and $systemProxy.AbsoluteUri -ne $Url.AbsoluteUri) { $routes += $systemProxy.AbsoluteUri }
    $routes
}

function Get-VisionAsset($Config, $Spec, [string[]]$Bases) {
    $file = Join-Path $Config.Cache $Spec.file
    if (Test-VisionAsset $file $Spec) { Write-Host "已校验 $($Spec.file)"; return $file }
    $partial = "$file.part"
    $chunkDir = "$file.parts"
    [void][IO.Directory]::CreateDirectory($chunkDir)
    $chunkSize = 16MB
    $segments = @(for ($start = 0L; $start -lt $Spec.size; $start += $chunkSize) {
        $end = [Math]::Min([long]$Spec.size - 1, $start + $chunkSize - 1)
        [pscustomobject]@{ Start = $start; End = $end; Size = $end - $start + 1; Path = Join-Path $chunkDir "$start.bin" }
    })
    foreach ($base in $Bases) {
        $url = "$base/$($Spec.file)"
        foreach ($route in (Get-CurlRoutes $url)) {
            $pending = @($segments | Where-Object { ![IO.File]::Exists($_.Path) -or (Get-Item -LiteralPath $_.Path).Length -ne $_.Size })
            if ($pending.Count) {
                Write-Host ("下载 {0}（{1}，剩余 {2} 段）" -f $Spec.file, ([uri]$url).Host, $pending.Count)
                $curlConfig = Join-Path $chunkDir 'download.cfg'
                $lines = foreach ($part in $pending) {
                    if ($part -ne $pending[0]) { 'next' }
                    'fail'; 'silent'; 'show-error'; 'location'
                    'proto = "=https"'; 'proto-redir = "=https"'
                    'connect-timeout = 8'; 'max-time = 180'; 'speed-time = 20'; 'speed-limit = 8192'
                    if ($route -ne 'default') { 'proxy = "' + $route + '"' }
                    'url = "' + $url + '?download=true&part=' + $part.Start + '"'
                    'range = "' + $part.Start + '-' + $part.End + '"'
                    'max-filesize = ' + $part.Size
                    'output = "' + $part.Path.Replace('\', '/') + '"'
                }
                [IO.File]::WriteAllLines($curlConfig, [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
                # Process small batches in parallel. The overall exit code describes only the last
                # transfer, so verify every expected file before accepting the assembled archive.
                & curl.exe --parallel --parallel-max 6 --config $curlConfig | Out-Host
                if (@($segments | Where-Object { ![IO.File]::Exists($_.Path) -or (Get-Item -LiteralPath $_.Path).Length -ne $_.Size }).Count) { continue }
            }
            $out = [IO.File]::Create($partial)
            try {
                foreach ($part in $segments) {
                    $inStream = [IO.File]::OpenRead($part.Path)
                    try { $inStream.CopyTo($out) } finally { $inStream.Dispose() }
                }
            } finally { $out.Dispose() }
            if (Test-VisionAsset $partial $Spec) {
                if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) }
                [IO.File]::Move($partial, $file)
                foreach ($part in $segments) { [IO.File]::Delete($part.Path) }
                $cfgFile = Join-Path $chunkDir 'download.cfg'
                if ([IO.File]::Exists($cfgFile)) { [IO.File]::Delete($cfgFile) }
                [IO.Directory]::Delete($chunkDir, $false)
                return $file
            }
            Write-Warning "SHA-256 校验失败，将重新下载 $($Spec.file)。"
            [IO.File]::Delete($partial)
            foreach ($part in $segments) { [IO.File]::Delete($part.Path) }
        }
    }
    throw "无法下载或校验 $($Spec.file)。请检查网络及系统 HTTPS 代理后重新运行 setup.ps1，已完成的分段会被复用。"
}

$config = Get-FilterLabVisionConfig
$gate = Enter-FilterLabVisionLock installing 30
try {
    [void][IO.Directory]::CreateDirectory($config.Cache)
    $package = Get-VisionAsset $config $config.Manifest.runtime @($config.Manifest.runtimeBase)
    foreach ($spec in @($config.Manifest.model, $config.Manifest.projector)) {
        [void](Get-VisionAsset $config $spec @($config.Manifest.modelScopeBase, $config.Manifest.modelBase))
    }
    if (![IO.File]::Exists((Join-Path $config.Runtime '.installed')) -or ![IO.File]::Exists($config.Exe)) {
        [void][IO.Directory]::CreateDirectory($config.Runtime)
        Expand-Archive -LiteralPath $package -DestinationPath $config.Runtime -Force
        if (![IO.File]::Exists($config.Exe)) { throw '运行引擎解压失败。' }
        [IO.File]::WriteAllText((Join-Path $config.Runtime '.installed'), $config.Manifest.runtime.sha256)
    }
    if (![IO.File]::Exists($config.Settings) -or [IO.File]::ReadAllText($config.Settings).Trim() -ne $Backend) {
        Stop-FilterLabVision
        [IO.File]::WriteAllText($config.Settings, $Backend)
    }
    $connected = Ensure-LocalVision
    Write-Host ("本地视觉模型已就绪，后端为 {0}。安装位置为 {1}。" -f $connected.Backend, $config.Root)
} finally { $gate.ReleaseMutex(); $gate.Dispose() }
