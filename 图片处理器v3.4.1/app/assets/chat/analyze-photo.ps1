param(
    [Parameter(Mandatory=$true)][string]$Image,
    [Parameter(Mandatory=$true)][string]$Response
)
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$result = @{ ok=$false; subject=''; profile='other' }
try {
    . (Join-Path $PSScriptRoot 'Ensure-LocalVision.ps1')
    . (Join-Path $PSScriptRoot 'model-request.ps1')
    $config = Get-FilterLabVisionConfig
    if (![IO.File]::Exists($config.Settings) -or ![IO.File]::Exists($config.Projector)) {
        throw 'Optional vision model is not installed.'
    }
    $file = Get-Item -LiteralPath $Image
    if ($file.Length -lt 8 -or $file.Length -gt 10MB) { throw 'Invalid preview size.' }
    $pixels = [IO.File]::ReadAllBytes($file.FullName)
    if ($pixels[0] -eq 137 -and $pixels[1] -eq 80 -and $pixels[2] -eq 78 -and $pixels[3] -eq 71) {
        $mime = 'image/png'
    } elseif ($pixels[0] -eq 255 -and $pixels[1] -eq 216) {
        $mime = 'image/jpeg'
    } else { throw 'Unsupported preview.' }

    # Let the model inspect the pixels before introducing any of the available
    # grading recipes. Subjects outside the recipe list can still be displayed.
    $schema = @{type='object';properties=[ordered]@{
        subject=@{type='string'}
    };required=@('subject');additionalProperties=$false}
    $vision = Ensure-LocalVision
    $payload = @{
        model=$vision.Model; temperature=0; max_tokens=80; stream=$false
        messages=@(@{role='user';content=@(
            @{type='image_url'; image_url=@{url=('data:'+$mime+';base64,'+[Convert]::ToBase64String($pixels))}},
            @{type='text';text='请看整张照片。用一个简短、具体的中文名词回答主要拍摄对象。餐饮照请辨认可见的食品或饮品本身，补充容器只在有必要时。辨别不清时用你能确定的上一级名称，不猜品种、品牌、配方、身份。多物体时选视觉主体。纯色、空白、抽象图案、主体模糊无法辨认时，subject 只填“不确定”。'}
        )})
        response_format=@{type='json_schema';json_schema=@{name='photo_subject';strict=$true;schema=$schema}}
    }
    $observed = Get-ModelResult $vision $payload
    if ($observed.subject -isnot [string]) {
        throw 'Unclear subject.'
    }
    $label = $observed.subject.Trim()
    if (!$label -or $label.Length -gt 32 -or $label -match '[\p{C}<>{}]|无法|不确定|看不清|无法辨认|可能是|^未知$') { throw 'Unclear subject.' }
    $profile = 'other'
    $rules = Import-Csv -LiteralPath (Join-Path $PSScriptRoot '../looks/subject-terms.tsv') -Encoding UTF8 -Delimiter "`t"
    foreach ($rule in $rules) {
        if ($label -match $rule.terms) { $profile = $rule.profile; break }
    }
    $result = @{ok=$true;subject=$label;profile=$profile}
} catch {
    # A missing optional model, an unavailable service or an uncertain observation
    # leaves the editor's existing recommendation usable.
    $result.reason=$_.Exception.Message
}
[IO.File]::WriteAllText($Response,($result | ConvertTo-Json -Compress),$utf8)
