function Get-ModelResult($session, $payload) {
    $utf8 = [Text.UTF8Encoding]::new($false)
    $uri = [Uri]$session.Endpoint
    if ($uri.Scheme -ne 'http' -or $uri.Host -ne '127.0.0.1' -or !$session.ApiKey) {
        throw 'Invalid local model endpoint.'
    }
    $http = [Net.HttpWebRequest]::Create($uri)
    $http.Proxy = $null
    $http.AllowAutoRedirect = $false
    $http.Timeout = 180000
    $http.ReadWriteTimeout = 180000
    $http.Method = 'POST'
    $http.ContentType = 'application/json; charset=utf-8'
    $http.Headers['Authorization'] = 'Bearer ' + $session.ApiKey
    $bytes = $utf8.GetBytes(($payload | ConvertTo-Json -Compress -Depth 12))
    $http.ContentLength = $bytes.Length
    $writer = $http.GetRequestStream()
    try { $writer.Write($bytes,0,$bytes.Length) } finally { $writer.Dispose() }
    $answer = $http.GetResponse()
    try {
        $reader = [IO.StreamReader]::new($answer.GetResponseStream(), $utf8)
        try { $json = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    } finally { $answer.Dispose() }
    if ($json.choices.Count -ne 1) { throw 'Model returned no answer.' }
    return ($json.choices[0].message.content | ConvertFrom-Json)
}
