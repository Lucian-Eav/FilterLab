param([string]$ChatScript = (Join-Path $PSScriptRoot '../../assets/chat/chat.ps1'))
# Optional integration check. Uses the locally installed language/vision model.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$work = New-Item -ItemType Directory (Join-Path ([IO.Path]::GetTempPath()) ('FilterLab-chat-'+[guid]::NewGuid()))
$requestFile = Join-Path $work.FullName 'request.json'
$responseFile = Join-Path $work.FullName 'response.json'
$ps = (Get-Command powershell.exe).Source
$question = '请用中文说一下这张照片的主体是什么，再谈一句画面构图。'
function Invoke-Turn($photo,$prompt,$history,$preset,$strength,$ev) {
    $packet = @{prompt=$prompt;history=$history;preset=$preset;strength=$strength;ev=$ev}
    [IO.File]::WriteAllText($requestFile,($packet | ConvertTo-Json -Depth 6),$utf8)
    if (Test-Path -LiteralPath $responseFile) { Remove-Item -LiteralPath $responseFile }
    & $ps -NoProfile -ExecutionPolicy Bypass -File $ChatScript -Image (Join-Path $PSScriptRoot $photo) -Request $requestFile -Response $responseFile
    $code = $LASTEXITCODE
    $reply = [IO.File]::ReadAllText($responseFile,$utf8) | ConvertFrom-Json
    if ($code -ne 0 -or !$reply.ok) { throw $reply.reply }
    Write-Host "$photo $($reply.action) [$($reply.preset), $($reply.strength), $($reply.ev)] $($reply.reply)"
    return $reply
}
try {
    $coffee = Invoke-Turn 'coffee.jpg' $question @() 0 60 0
    if ($coffee.action -ne 'discuss' -or $coffee.reply -notmatch '咖啡|杯|饮品|espresso|coffee|cup') {
        throw 'Coffee photo description did not identify its contents.'
    }
    $cat = Invoke-Turn 'chelsea.jpg' $question @() 0 60 0
    if ($cat.action -ne 'discuss' -or $cat.reply -notmatch '猫|貓|cat|kitten') {
        throw 'Cat photo description did not identify its contents.'
    }
    $history = @(@{role='user';content=$question},@{role='assistant';content=$cat.reply})
    $edit = Invoke-Turn 'chelsea.jpg' '给它试试银盐黑白，强度 80%，曝光不变。' $history 0 60 0
    if ($edit.action -ne 'preview' -or $edit.preset -ne 5 -or $edit.strength -ne 80 -or $edit.ev -ne 0) {
        throw 'The explicit request did not produce the requested editable preview.'
    }
    $history += @(@{role='user';content='给它试试银盐黑白，强度 80%，曝光不变。'},@{role='assistant';content=$edit.reply})
    $next = Invoke-Turn 'chelsea.jpg' '保留刚才的黑白风格，把强度减到 55%，再稍微提亮一点。' $history 5 80 0
    if ($next.action -ne 'preview' -or $next.preset -ne 5 -or $next.strength -ne 55 -or $next.ev -le 0) {
        throw 'The follow-up did not preserve the style and adjust the previous preview.'
    }
    $new = Invoke-Turn 'coffee.jpg' '给这张图套用醇棕暖调，强度 65%，曝光不变。' @() 0 60 0
    if ($new.action -ne 'preview' -or $new.preset -ne 11 -or $new.strength -ne 65 -or $new.ev -ne 0) {
        throw 'The named coffee preset was not selectable through chat.'
    }
    $paper = Invoke-Turn 'coffee.jpg' '请淡化纸面阴影，强度 70%。' @() 0 60 0
    if ($paper.action -ne 'paper' -or $paper.strength -ne 70) { throw 'Wrong paper repair.' }
    $natural = Invoke-Turn 'chelsea.jpg' '把整张照片做一次自然调光。' @() 0 60 0
    if ($natural.action -ne 'natural') { throw 'Wrong natural lighting operation.' }
} finally {
    foreach ($file in @($requestFile,$responseFile)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    Remove-Item -LiteralPath $work.FullName
}
