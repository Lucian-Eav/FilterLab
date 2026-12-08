# Dot-source this file. Ensure-LocalVision returns the authenticated loopback endpoint.
function Get-FilterLabVisionConfig {
    $manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $PSScriptRoot 'vision-manifest.json') | ConvertFrom-Json
    $root = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'FilterLab\vision'
    $weights = Join-Path $root 'cache'
    $runtime = Join-Path $root $manifest.runtimeRelease
    [pscustomobject]@{
        Root = $root; Cache = $weights; Manifest = $manifest; Runtime = $runtime
        Exe = Join-Path $runtime 'llama-server.exe'
        ModelFile = Join-Path $weights $manifest.model.file
        Projector = Join-Path $weights $manifest.projector.file
        Settings = Join-Path $root 'backend.txt'
        State = Join-Path $root 'server.json'
        KeyFile = Join-Path $root 'server.key'
        Port = 18765; BaseUrl = 'http://127.0.0.1:18765'; Alias = 'filterlab-qwen3-vl-2b'
    }
}

function Enter-FilterLabVisionLock([string]$Name, [int]$Seconds) {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $gate = New-Object Threading.Mutex($false, "Local\FilterLab.Vision.$sid.$Name")
    try {
        try { $taken = $gate.WaitOne([TimeSpan]::FromSeconds($Seconds)) } catch [Threading.AbandonedMutexException] { $taken = $true }
        if (!$taken) { throw "FilterLab is still $Name. Try again later." }
        return $gate
    } catch { $gate.Dispose(); throw }
}

function Get-FilterLabVisionOwner($Config, [switch]$AllowSocketIdentity) {
    if (![IO.File]::Exists($Config.State)) { return }
    $saved = [IO.File]::ReadAllText($Config.State) | ConvertFrom-Json
    try {
        $proc = Get-Process -Id ([int]$saved.pid) -ErrorAction Stop
        if ($proc.Path -ieq $Config.Exe -and [string]$proc.StartTime.ToUniversalTime().Ticks -eq $saved.started) {
            return [pscustomobject]@{ Process = $proc; Backend = [string]$saved.backend }
        }
    } catch {
        # A desktop child may inspect sockets but not processes outside its job.
    }
    if ($AllowSocketIdentity -and $saved.listenerStarted) {
        $sockets = @(Get-FilterLabVisionListener $Config)
        if ($sockets.Count -eq 1 -and $sockets[0].LocalAddress -eq '127.0.0.1' -and
            $sockets[0].OwningProcess -eq [int]$saved.pid -and $sockets[0].CreationTime -and
            [string]$sockets[0].CreationTime.ToUniversalTime().Ticks -eq $saved.listenerStarted) {
            return [pscustomobject]@{ Process = [pscustomobject]@{ Id = [int]$saved.pid }; Backend = [string]$saved.backend }
        }
    }
}

function Get-FilterLabVisionListener($Config) {
    # Consult the OS before sending the bearer key or any application data to this port.
    @(Get-NetTCPConnection -LocalPort $Config.Port -State Listen -ErrorAction SilentlyContinue) |
        Where-Object { $_.LocalAddress -in @('127.0.0.1', '0.0.0.0', '::') }
}

function Get-FilterLabVulkanDevice([string]$Engine) {
    $ErrorActionPreference = 'Continue'
    $devices = @(& $Engine --list-devices 2>&1 | ForEach-Object {
        if ("$_" -match '^\s*(Vulkan\d+):\s*(.+)') {
            [pscustomobject]@{ Name = $Matches[1]; Description = $Matches[2] }
        }
    })
    # On hybrid laptops the integrated adapter often appears before the discrete one.
    $preferred = $devices | Where-Object { $_.Description -match 'NVIDIA|Radeon RX|Intel.*Arc.*A[357]\d\d' } | Select-Object -First 1
    if ($preferred) { return $preferred.Name }
    if ($devices.Count) { return $devices[0].Name }
}

function Get-FilterLabVisionConnection($Config, $Owner) {
    $listeners = @(Get-FilterLabVisionListener $Config)
    if ($listeners.Count -ne 1 -or $listeners[0].LocalAddress -ne '127.0.0.1' -or
        $listeners[0].OwningProcess -ne $Owner.Process.Id) {
        throw 'FilterLab cannot verify the owner of its local vision endpoint (port 18765).'
    }
    $key = [IO.File]::ReadAllText($Config.KeyFile).Trim()
    $request = [Net.HttpWebRequest]::Create("$($Config.BaseUrl)/v1/models")
    $request.Proxy = $null
    $request.AllowAutoRedirect = $false
    $request.Timeout = 5000
    $request.Headers['Authorization'] = "Bearer $key"
    $response = $request.GetResponse()
    try {
        if ([int]$response.StatusCode -ne 200) { throw 'The local vision server is not ready.' }
        $reader = New-Object IO.StreamReader($response.GetResponseStream(), [Text.Encoding]::UTF8)
        try { $models = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    } finally { $response.Close() }
    if ($Config.Alias -notin @($models.data.id)) { throw 'The requested vision model is not loaded.' }
    if ($Owner.Process -is [Diagnostics.Process] -and $listeners[0].CreationTime) {
        $saved = [IO.File]::ReadAllText($Config.State) | ConvertFrom-Json
        if (!$saved.listenerStarted) {
            $saved | Add-Member -NotePropertyName listenerStarted -NotePropertyValue ([string]$listeners[0].CreationTime.ToUniversalTime().Ticks)
            [IO.File]::WriteAllText($Config.State, ($saved | ConvertTo-Json -Compress))
        }
    }
    [pscustomobject]@{
        BaseUrl = $Config.BaseUrl; Endpoint = "$($Config.BaseUrl)/v1/chat/completions"
        Model = $Config.Alias; Backend = $Owner.Backend; ApiKey = $key
    }
}

function Stop-FilterLabVision {
    $config = Get-FilterLabVisionConfig
    $gate = Enter-FilterLabVisionLock starting 180
    try {
        $owner = Get-FilterLabVisionOwner $config
        if ($owner) {
            $owner.Process.Kill()
            [void]$owner.Process.WaitForExit(5000)
        }
        foreach ($path in @($config.State, $config.KeyFile)) {
            if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
        }
    } finally { $gate.ReleaseMutex(); $gate.Dispose() }
}

function Ensure-LocalVision {
    $ErrorActionPreference = 'Stop'
    $config = Get-FilterLabVisionConfig
    $gate = Enter-FilterLabVisionLock starting 180
    try {
        if (![IO.File]::Exists($config.Exe) -or ![IO.File]::Exists($config.Settings) -or
            (Get-Item -LiteralPath $config.ModelFile -ErrorAction SilentlyContinue).Length -ne $config.Manifest.model.size -or
            (Get-Item -LiteralPath $config.Projector -ErrorAction SilentlyContinue).Length -ne $config.Manifest.projector.size) {
            throw '请先运行 assets\chat\setup.ps1 安装本地视觉模型，然后重新发送。'
        }
        $owner = Get-FilterLabVisionOwner $config
        if (!$owner) { $owner = Get-FilterLabVisionOwner $config -AllowSocketIdentity }
        if ($owner) { return Get-FilterLabVisionConnection $config $owner }
        if (@(Get-FilterLabVisionListener $config).Count -gt 0) {
            throw '本地端口 18765 已被其他程序使用。请释放该端口后重试。'
        }

        $keyBytes = New-Object byte[] 32
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        try { $rng.GetBytes($keyBytes) } finally { $rng.Dispose() }
        [IO.File]::WriteAllText($config.KeyFile, [Convert]::ToBase64String($keyBytes), [Text.Encoding]::ASCII)
        $requested = [IO.File]::ReadAllText($config.Settings).Trim()
        $device = if ($requested -ne 'cpu') { Get-FilterLabVulkanDevice $config.Exe }
        $backends = if ($device) { @('vulkan', 'cpu') } else { @('cpu') }
        $lastProblem = ''
        foreach ($backend in $backends) {
            $launchArgs = @('-m', ('"{0}"' -f $config.ModelFile), '--mmproj', ('"{0}"' -f $config.Projector),
                '--alias', $config.Alias, '--host', '127.0.0.1', '--port', [string]$config.Port,
                '--api-key-file', ('"{0}"' -f $config.KeyFile), '--offline', '--log-disable', '--no-webui',
                '--no-cache-prompt', '--cache-ram', '0', '--sleep-idle-seconds', '300', '-c', '4096', '-np', '1')
            if ($backend -eq 'cpu') { $launchArgs += @('--device', 'none', '-ngl', '0', '--no-mmproj-offload') }
            else { $launchArgs += @('--device', $device, '-ngl', 'all') }
            $proc = Start-Process -FilePath $config.Exe -WorkingDirectory $config.Runtime -ArgumentList $launchArgs -PassThru -WindowStyle Hidden
            $ready = $false
            try {
                $state = @{ pid = $proc.Id; started = [string]$proc.StartTime.ToUniversalTime().Ticks; backend = $backend }
                [IO.File]::WriteAllText($config.State, ($state | ConvertTo-Json -Compress))
                $until = [DateTime]::UtcNow.AddSeconds(75)
                do {
                    if ($proc.HasExited) { throw "llama-server exited with code $($proc.ExitCode)." }
                    try {
                        $connection = Get-FilterLabVisionConnection $config ([pscustomobject]@{ Process = $proc; Backend = $backend })
                        $ready = $true
                        return $connection
                    } catch { $lastProblem = $_.Exception.Message }
                    Start-Sleep -Milliseconds 400
                } while ([DateTime]::UtcNow -lt $until)
            } catch { $lastProblem = $_.Exception.Message }
            finally {
                if (!$ready -and !$proc.HasExited) { $proc.Kill(); [void]$proc.WaitForExit(5000) }
                $proc.Dispose()
            }
        }
        throw "本地视觉模型启动失败。运行 assets\chat\setup.ps1 重新校验安装。$lastProblem"
    } finally { $gate.ReleaseMutex(); $gate.Dispose() }
}
