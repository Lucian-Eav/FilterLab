param(
    [ValidateSet('copy','paste','roundtrip')] [string] $Action,
    [string] $ImagePath,
    [string] $ResultPath
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
if ($Action -in 'copy','roundtrip') {
    $bitmap = [System.Drawing.Bitmap]::new($ImagePath)
    $data = [System.Windows.Forms.DataObject]::new()
    $data.SetImage($bitmap)
    if ($Action -eq 'copy') {
        [System.Windows.Forms.Clipboard]::SetDataObject($data, $true, 5, 80)
        $bitmap.Dispose()
        exit 0
    }
} else {
    $data = [System.Windows.Forms.Clipboard]::GetDataObject()
}
if ($null -ne $data -and $data.GetDataPresent('PNG')) {
    $stream = $data.GetData('PNG')
    if ($stream -is [System.IO.Stream]) {
        $output = [System.IO.File]::Create($ResultPath)
        try { $stream.Position = 0; $stream.CopyTo($output) } finally { $output.Dispose() }
        exit 0
    }
}
if ($null -ne $data -and $data.GetDataPresent([System.Windows.Forms.DataFormats]::Bitmap)) {
    $photo = $data.GetData([System.Windows.Forms.DataFormats]::Bitmap)
    $photo.Save($ResultPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $photo.Dispose()
    exit 0
}
if ($null -ne $data -and $data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) {
    $paths = @($data.GetData([System.Windows.Forms.DataFormats]::FileDrop) | Where-Object {
        [System.IO.Path]::GetExtension($_) -match '^\.(jpe?g|png|tiff?|bmp)$' -and [System.IO.File]::Exists($_)
    })
    if ($paths.Count -gt 0) {
        [System.IO.File]::WriteAllLines("$ResultPath.txt", [string[]]$paths)
        exit 0
    }
}
exit 4
