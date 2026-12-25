# Draws the Cofre icon (a white chest with a gold lock on a blue rounded square) and
# writes windows/runner/resources/app_icon.ico, assets/app_icon.png and the extension's icons. Run from the project folder:
#   powershell -ExecutionPolicy Bypass -File tools\make_icon.ps1 [-Preview out.png]
param([string]$Preview)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function New-RoundedRect([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = 2 * $r
  $path.AddArc($x, $y, $d, $d, 180, 90)
  $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $path.CloseFigure()
  return $path
}

# -Padded leaves the transparent border the Chrome Web Store asks for (96 of 128).
function Get-IconPng([int]$size, [switch]$Padded) {
  $bmp = New-Object System.Drawing.Bitmap($size, $size)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'
  $g.PixelOffsetMode = 'HighQuality'
  $g.Clear([System.Drawing.Color]::Transparent)
  $g.ScaleTransform($size / 256.0, $size / 256.0) # draw on a 256 x 256 grid
  if ($Padded) { $g.TranslateTransform(25.6, 25.6); $g.ScaleTransform(0.8, 0.8) }

  $blue = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(0x25, 0x57, 0xD6))
  $white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
  $g.FillPath($blue, (New-RoundedRect 8 8 240 240 54))

  $small = $size -le 24 # fewer details, or they blur together
  $lid = New-Object System.Drawing.Drawing2D.GraphicsPath
  $lid.AddArc(44, 56, 84, 84, 180, 90)
  $lid.AddArc(128, 56, 84, 84, 270, 90)
  $lid.AddLine(212, 112, 44, 112)
  $lid.CloseFigure()
  $g.FillPath($white, $lid)
  $g.FillPath($white, (New-RoundedRect 44 124 168 78 14)) # box
  $g.FillRectangle($white, 44, 124, 168, 30)
  if (-not $small) { # bands
    $g.FillRectangle($blue, 72, 50, 9, 160)
    $g.FillRectangle($blue, 175, 50, 9, 160)
  }
  $gold = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(0xFF, 0xC2, 0x3D))
  $g.FillPath($blue, (New-RoundedRect 100 96 56 62 14)) # lock
  $g.FillPath($gold, (New-RoundedRect 109 105 38 44 8))
  if (-not $small) { # keyhole
    $g.FillEllipse($blue, 121, 114, 14, 14)
    $g.FillRectangle($blue, 125, 122, 6, 16)
  }

  $g.Dispose()
  $ms = New-Object System.IO.MemoryStream
  $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
  return , $ms.ToArray()
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$images = @{}
foreach ($s in $sizes) { $images[$s] = Get-IconPng $s }

$out = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter($out)
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
foreach ($s in $sizes) {
  $w.Write([byte]($s % 256)); $w.Write([byte]($s % 256)) # 0 means 256
  $w.Write([byte]0); $w.Write([byte]0)
  $w.Write([uint16]1); $w.Write([uint16]32)
  $w.Write([uint32]$images[$s].Length); $w.Write([uint32]$offset)
  $offset += $images[$s].Length
}
foreach ($s in $sizes) { $w.Write([byte[]]$images[$s]) }
$w.Flush()

$root = Split-Path -Parent $PSScriptRoot
[IO.File]::WriteAllBytes((Join-Path $root 'windows\runner\resources\app_icon.ico'), $out.ToArray())
foreach ($s in 16, 32, 48, 128) {
  [IO.File]::WriteAllBytes((Join-Path $root "extension\icons\$s.png"), (Get-IconPng $s -Padded:($s -eq 128)))
}
New-Item -ItemType Directory -Force (Join-Path $root 'assets') | Out-Null
[IO.File]::WriteAllBytes((Join-Path $root 'assets\app_icon.png'), $images[256])
if ($Preview) { [IO.File]::WriteAllBytes($Preview, $images[256]) }
"Icon written: $($out.Length) bytes"
