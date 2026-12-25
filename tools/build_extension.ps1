# Packs the browser extension for the Chrome Web Store:
# build\store\cofre-extension-<version>.zip, and the same files unpacked next to it.
#   powershell -ExecutionPolicy Bypass -File tools\build_extension.ps1
# The store gives the extension its own ID, so the "key" that fixes the ID of
# the copy in the installer is left out.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root 'extension'
$out = Join-Path $root 'build\store'
$files = Join-Path $out 'extension'
if (Test-Path $files) { Remove-Item $files -Recurse -Force }
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item $source $files -Recurse
Remove-Item (Join-Path $files 'ID.txt')

$manifest = Join-Path $files 'manifest.json'
$text = [IO.File]::ReadAllText($manifest)
$stripped = [regex]::Replace($text, '(?m)^\s*"key":\s*"[^"]*",\r?\n', '')
if ($stripped -eq $text) { throw 'No "key" line found in manifest.json.' }
$version = ($stripped | ConvertFrom-Json).version
[IO.File]::WriteAllText($manifest, $stripped) # UTF-8 without a byte order mark

$zip = Join-Path $out "cofre-extension-$version.zip"
if (Test-Path $zip) { Remove-Item $zip }
$archive = [IO.Compression.ZipFile]::Open($zip, 'Create')
try {
  foreach ($f in Get-ChildItem $files -Recurse -File) {
    # Compress-Archive would write backslashes in the names.
    $name = $f.FullName.Substring($files.Length + 1).Replace('\', '/')
    [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $f.FullName, $name)
  }
} finally { $archive.Dispose() }
Get-Item $zip | Select-Object FullName, Length
