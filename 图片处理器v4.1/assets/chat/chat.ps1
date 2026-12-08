param(
    [Parameter(Mandatory=$true)][string]$Image,
    [Parameter(Mandatory=$true)][string]$Request,
    [Parameter(Mandatory=$true)][string]$Response
)
# A single local request. Both desktop clients use this file-based UTF-8 contract.
# User/model text is data. Only the enumerated photo settings leave this bridge.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$limits = @{ strength = @(0,100); ev = @(-1,1) }
$repairs = @('natural','shadows','paper','stripes','freqsoft','freqdetail')
$actions = @('discuss','preview') + $repairs

function Get-Setting($object, [string]$name) {
    $value = $object.$name
    if ($null -eq $value -or $value -is [bool] -or $value -is [string] -or
        $value -is [array] -or $value -is [System.Management.Automation.PSCustomObject]) {
        throw "Invalid numeric $name."
    }
    $n = [double]$value
    $min, $max = $limits[$name]
    if ([double]::IsNaN($n) -or [double]::IsInfinity($n) -or $n -lt $min -or $n -gt $max) {
        throw "Out-of-range $name."
    }
    if ($name -ne 'ev') {
        if ($n -ne [Math]::Floor($n)) { throw "Invalid integer $name." }
        return [int]$n
    }
    return [Math]::Round($n,2)
}

. (Join-Path $PSScriptRoot 'model-request.ps1')

function Get-RequestedExposure([string]$prompt, [double]$base, [double]$suggested) {
    # Respect an explicit whole-frame instruction when a small model follows only
    # the first half of a compound request. Do not turn local or conditional edits
    # into a global exposure adjustment.
    if ($prompt -match '不要(?:再)?(?:提亮|加亮|调亮|压暗|调暗)|不用(?:再)?(?:提亮|调亮|调暗)|曝光不变|保持.{0,3}曝光(?:不变)?') {
        return $base
    }
    if ($prompt -match '不要|不用|别|不想|不能|避免|如果|局部|仅|只把|只给|背景|天空|脸|面部|高光|暗部|阴影') {
        return $suggested
    }
    if ($prompt -match '(?:曝光(?:补偿)?|EV)\s*(?:设为|设成|设置为|调到|调成|改为|到|为|=)?\s*([+\-−]?\d+(?:\.\d+)?)\s*EV\b') {
        $target = [double]::Parse($matches[1].Replace('−','-'),[Globalization.CultureInfo]::InvariantCulture)
        return [Math]::Round([Math]::Max(-1.0,[Math]::Min(1.0,$target)),2)
    }
    $up = $prompt -match '(?:提亮|调亮|变亮|亮一点|亮一些|亮一[点些]|增加曝光|提高曝光|brighter|brighten)'
    $down = $prompt -match '(?:压暗|调暗|变暗|暗一点|暗一些|降低曝光|减小曝光|darker|darken)'
    if ($up -and !$down -and $suggested -le $base) { return [Math]::Round([Math]::Min(1.0,$base+.2),2) }
    if ($down -and !$up -and $suggested -ge $base) { return [Math]::Round([Math]::Max(-1.0,$base-.2),2) }
    return $suggested
}

$status = 1
try {
    $catalog = @(Import-Csv -LiteralPath (Join-Path $PSScriptRoot '../looks/presets.tsv') -Delimiter "`t" -Encoding UTF8)
    if (!$catalog.Count) { throw 'Missing photo style catalog.' }
    $limits.preset = @(0,($catalog.Count-1))
    $imageFile = Get-Item -LiteralPath $Image
    $requestFile = Get-Item -LiteralPath $Request
    if ($requestFile.Length -gt 131072) { throw 'Request is too large.' }
    $data = [IO.File]::ReadAllText($requestFile.FullName,$utf8) | ConvertFrom-Json
    if ($data.prompt -isnot [string] -or !$data.prompt.Trim() -or $data.prompt.Length -gt 2000) {
        throw 'The question must contain 1 to 2000 characters.'
    }
    $prompt = $data.prompt.Trim()
    $exportOnly = $prompt -match '(?:导出|压缩|压到|压成|存成|保存为|另存|export|compress).{0,48}(?:jpe?g|\d\s*(?:[KM]i?B|兆))|jpe?g.{0,12}(?:导出|压到|压成)' -and
        $prompt -notmatch '频域|纹理|条纹|颗粒|伪影|细节|色块|滤波|构图|色调|滤镜|噪|摩尔'
    if ($exportOnly) {
        $guide=@{ok=$true;action='discuss';reply='可以在编辑器的导出选项中选择「按大小导出 JPEG」，设置文件上限并查看压缩效果。'}
        [IO.File]::WriteAllText($Response,($guide | ConvertTo-Json -Compress),$utf8)
        exit 0
    }
    if ($imageFile.Length -lt 8 -or $imageFile.Length -gt 10MB) { throw 'Invalid preview size.' }
    $pic = [IO.File]::ReadAllBytes($imageFile.FullName)
    if ($pic[0] -eq 137 -and $pic[1] -eq 80 -and $pic[2] -eq 78 -and $pic[3] -eq 71) {
        $mime = 'image/png'
    } elseif ($pic[0] -eq 255 -and $pic[1] -eq 216) {
        $mime = 'image/jpeg'
    } else { throw 'Provide a PNG or JPEG preview.' }

    $current = [ordered]@{
        preset=Get-Setting $data 'preset'
        strength=Get-Setting $data 'strength'
        ev=Get-Setting $data 'ev'
    }
    $systemText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'photo-chat.txt'),$utf8)
    $numbered = for ($i=0; $i -lt $catalog.Count; $i++) { [string]$i + ' ' + $catalog[$i].name }
    $messages = @(@{role='system'; content=$systemText.Replace('{PRESETS}',($numbered -join '、'))})
    $prior = @()
    foreach ($turn in @($data.history | Select-Object -Last 8)) {
        if ($null -eq $turn -or $turn.role -cnotin @('user','assistant') -or $turn.content -isnot [string]) { continue }
        if ($turn.content.Trim()) {
            $prior += @{role=$turn.role;content=$turn.content.Substring(0,[Math]::Min(500,$turn.content.Length))}
        }
    }
    $currentText = $current | ConvertTo-Json -Compress
    if ($data.repairGoal -cin $repairs) {
        $currentText += "；当前修复预览：$($data.repairGoal)，强度 $(Get-Setting $data.repairSettings 'strength')%。"
    }
    $priorText = ConvertTo-Json -InputObject $prior -Compress -Depth 4
    $instructions = [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'turn-labels.txt'),$utf8)
    $question = $instructions[0] + $priorText + "`n" + $instructions[1] + $currentText + "`n" + $instructions[2] + $data.prompt.Trim()
    $messages += @{role='user'; content=@(
        @{type='image_url';image_url=@{url=('data:'+$mime+';base64,'+[Convert]::ToBase64String($pic))}},
        @{type='text';text=$question}
    )}
    $schema = @{type='object';properties=[ordered]@{
        action=@{type='string';enum=$actions}
        preset=@{type='integer';minimum=0;maximum=($catalog.Count-1)}
        strength=@{type='integer';minimum=0;maximum=100}
        exposureChange=@{type='string';enum=@('keep','brighter','darker','set')}
        evHundredths=@{type='integer';minimum=-100;maximum=100}
        reply=@{type='string'}
    };required=@('action','preset','strength','exposureChange','evHundredths','reply');additionalProperties=$false}

    . (Join-Path $PSScriptRoot 'Ensure-LocalVision.ps1')
    $vision = Ensure-LocalVision
    $payload = @{
        model=$vision.Model; messages=$messages; temperature=0; max_tokens=420; stream=$false
        response_format=@{type='json_schema';json_schema=@{name='photo_advice';strict=$true;schema=$schema}}
    }
    $proposal = Get-ModelResult $vision $payload
    if ($proposal.reply -isnot [string] -or !$proposal.reply.Trim() -or $proposal.reply.Length -gt 2000 -or
        $proposal.action -cnotin $actions) { throw 'Invalid model reply.' }
    # A filter chosen by name in a direct edit request has the same meaning as
    # selecting that thumbnail. Let the model handle comparisons and questions.
    $explicit = [regex]::IsMatch($data.prompt,'套用|应用|换成|改成|切换到|试一下|试试|试用|调成|使用|来个') -and
        ![regex]::IsMatch($data.prompt,'不要|不用|别用|不想|还是|或者|为什么|什么区别|是否|会怎样|[?？]')
    if ($explicit) {
        $named = @(for ($i=0; $i -lt $catalog.Count; $i++) {
            if ($data.prompt.Contains($catalog[$i].name)) { $i }
        })
        if ($named.Count -eq 1) {
            $proposal.preset = $named[0]
            $proposal.action = 'preview'
            if ($data.prompt -match '强度\s*(?:为|设为|设置为|设成|改为|调到|调成)?\s*(100|[1-9]?\d)\s*[%％]') {
                $proposal.strength = [int]$matches[1]
            }
        }
    }
    # The model interprets free-form requests. Preserve explicit quantities and
    # never turn a request for an explanation into an edit suggestion.
    $informational = $prompt -match '为什么|为何|什么原因|原理是什么|只(?:想)?(?:问|解释|讨论)|只说|不要(?:改图|修改|处理|动图)|^(?:怎样|如何|怎么)(?:才?能|会|做|去|减|调|提|导出)'
    if ($informational) { $proposal.action = 'discuss' }
    elseif ($prompt -match '^(?:请|帮我|我想|要|想|给|对|在|做|用|进行|一下|这张|照片|原图|图片|的|个|一次|\s)*(?:频域滤波|频域中?进行滤波|在频域滤波)[。！!\s]*$') {
        $proposal.action='discuss'
        $proposal.reply='你最想改变哪种细节？例如压掉重复的细条纹、柔化杂乱的细纹，或让边缘纹理更清楚。'
    }
    elseif ($prompt -notmatch '不要(?:做|用|进行)?低通|不要(?:做|用|进行)?高频增强|只解释|[?？]' -and $prompt -match '频域低通|用低通|做低通') {
        $proposal.action='freqsoft'
    }
    elseif ($prompt -notmatch '不要(?:做|用|进行)?高频增强|只解释|[?？]' -and $prompt -match '高频增强|频域细节增强') {
        $proposal.action='freqdetail'
    }
    elseif ($prompt -notmatch '不要|不用|别|如果|还是|或者|[?？]' -and
            $prompt -match '(?:淡化|减轻|去除|减弱).{0,6}(?:纸面|纸张|笔记|文档).{0,5}(?:阴影|阴暗)') {
        $proposal.action = 'paper'
    }
    elseif ($prompt -notmatch '不要|不用|别|如果|还是|或者|[?？]' -and
            $prompt -match '^(?:请|帮我|把整张照片|给这张照片|做一次|自动|整体|\s)*自然调光[。！!\s]*$') {
        $proposal.action = 'natural'
    }
    elseif ($data.repairGoal -cin $repairs -and $prompt -match '^(?:请|再|把|将|效果|修复|这个|的|\s)*强度(?:调到|减到|改为|设为|设成|调整到|调成|调为|到|为|\s)*(\d{1,3})\s*[%％][。！!\s]*$' -and
            [int]$matches[1] -le 100) {
        $proposal.action = $data.repairGoal
        $proposal.strength = [int]$matches[1]
    }
    elseif ($current.preset -gt 0 -and $prompt -match '(?:保留|保持|沿用).{0,16}(?:风格|滤镜)' -and
            $prompt -match '强度|曝光' -and $prompt -notmatch '暗部|条纹|阴影|导出') {
        $proposal.action = 'preview'
        $proposal.preset = $current.preset
        if ($prompt -match '强度.{0,6}?(\d{1,3})\s*[%％]' -and [int]$matches[1] -le 100) {
            $proposal.strength = [int]$matches[1]
        }
    }
    $settings = $current
    if ($proposal.action -cin $repairs) {
        $strength = Get-Setting $proposal 'strength'
        if ($prompt -match '(?<![\d.\-])(100|[1-9]?\d)\s*[%％]') { $strength = [int]$matches[1] }
        $settings = @{preset=0;strength=$strength;ev=0}
        $repairNames = @{natural='自然调光';shadows='提亮暗部';paper='淡化纸面阴影';stripes='频域陷波去条纹';freqsoft='频域柔化细纹';freqdetail='频域细节增强'}
        $explanation = switch ($proposal.action) {
            'stripes' {'预览时会检测成对的周期峰，只衰减峰值附近的频率。没有明确峰值时会保留原图。'}
            'freqsoft' {'预览时会根据照片频谱选择低通范围，让细碎纹理变淡。细小文字也可能变软。'}
            'freqdetail' {'预览时会根据照片频谱增强较高频率，保留整体明暗。已有颗粒也可能更明显。'}
            default {'可以先比较处理前后的画面，再决定是否应用。'}
        }
        $proposal.reply = "建议用「$($repairNames[$proposal.action])」，强度 $strength%。$explanation"
    }
    if ($proposal.action -ceq 'preview') {
        $ev = switch -CaseSensitive ($proposal.exposureChange) {
            'keep'     { $current.ev }
            'brighter' { [Math]::Min(1.0,$current.ev+.2) }
            'darker'   { [Math]::Max(-1.0,$current.ev-.2) }
            'set'      {
                if ($proposal.evHundredths -isnot [int] -and $proposal.evHundredths -isnot [long]) { throw 'Invalid exposure.' }
                if ([Math]::Abs([double]$proposal.evHundredths) -gt 100) { throw 'Invalid exposure.' }
                $proposal.evHundredths/100.
            }
            default { throw 'Invalid exposure change.' }
        }
        $ev = Get-RequestedExposure $data.prompt $current.ev $ev
        $settings = @{preset=Get-Setting $proposal 'preset';strength=Get-Setting $proposal 'strength';ev=[Math]::Round($ev,2)}
        $same = $current.preset -eq $settings.preset -and $current.strength -eq $settings.strength -and $current.ev -eq $settings.ev
        $bothOriginal = ($current.preset -eq 0 -or $current.strength -eq 0) -and
                        ($settings.preset -eq 0 -or $settings.strength -eq 0)
        if ($same -or $bothOriginal) { $proposal.action = 'discuss'; $settings = $current }
    }
    $result = [ordered]@{ok=$true;reply=$proposal.reply.Trim();action=$proposal.action
        preset=$settings.preset; strength=$settings.strength; ev=$settings.ev}
    $status = 0
} catch {
    $result = @{ok=$false;reply=$_.Exception.Message;action='discuss';preset=0;strength=0;ev=0}
}
[IO.File]::WriteAllText($Response,($result | ConvertTo-Json -Compress),$utf8)
exit $status
