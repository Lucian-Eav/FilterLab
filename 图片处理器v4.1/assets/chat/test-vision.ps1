[CmdletBinding()]
param([Parameter(Mandatory)][string]$Photo, [string]$ExpectedPattern)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Ensure-LocalVision.ps1')
$first = Ensure-LocalVision
$second = Ensure-LocalVision
if ($first.ApiKey -cne $second.ApiKey) { throw 'A second call did not reuse the same server.' }

function Invoke-VisionTestRequest([string]$Key, [string]$Json) {
    $request = [Net.HttpWebRequest]::Create($first.Endpoint)
    $request.Proxy = $null
    $request.AllowAutoRedirect = $false
    $request.Method = 'POST'
    $request.ContentType = 'application/json; charset=utf-8'
    $request.Timeout = 180000
    if ($Key) { $request.Headers['Authorization'] = "Bearer $Key" }
    $body = [Text.Encoding]::UTF8.GetBytes($Json)
    $request.ContentLength = $body.Length
    $stream = $request.GetRequestStream()
    try { $stream.Write($body, 0, $body.Length) } finally { $stream.Dispose() }
    $response = $request.GetResponse()
    try {
        $reader = New-Object IO.StreamReader($response.GetResponseStream(), [Text.Encoding]::UTF8)
        try { $reader.ReadToEnd() } finally { $reader.Dispose() }
    } finally { $response.Close() }
}

# Prove requests to the actual chat route require the bearer key before sending the photo.
try { [void](Invoke-VisionTestRequest '' '{}'); throw 'Unauthenticated chat was accepted.' }
catch [Net.WebException] {
    if ($null -eq $_.Exception.Response -or [int]$_.Exception.Response.StatusCode -ne 401) { throw }
    $_.Exception.Response.Close()
}
$file = Get-Item -LiteralPath $Photo
$mime = switch ($file.Extension.ToLowerInvariant()) {
    '.jpg' { 'image/jpeg' } '.jpeg' { 'image/jpeg' } '.png' { 'image/png' }
    default { throw 'Pass a JPEG or PNG photo.' }
}
$encoded = [Convert]::ToBase64String([IO.File]::ReadAllBytes($file.FullName))
$payload = @{
    model = $first.Model; temperature = 0.0; max_tokens = 100
    messages = @(@{ role = 'user'; content = @(
        @{ type = 'text'; text = '用一句中文描述这张照片中的主要对象。' },
        @{ type = 'image_url'; image_url = @{ url = "data:$mime;base64,$encoded" } }
    ) })
} | ConvertTo-Json -Depth 9 -Compress
$reply = (Invoke-VisionTestRequest $first.ApiKey $payload | ConvertFrom-Json).choices[0].message.content
if ([string]::IsNullOrWhiteSpace($reply) -or ($ExpectedPattern -and $reply -notmatch $ExpectedPattern)) {
    throw "Unexpected photo description: $reply"
}
[pscustomobject]@{ Backend = $first.Backend; Photo = $file.Name; Description = $reply; Authentication = '401 without key' }
