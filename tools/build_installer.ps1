# Builds the release version and its installer, build\installer\Cofre-Setup-<version>.exe.
# Needs Flutter, Visual Studio with C++, and Inno Setup 6. Run from anywhere:
#   powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1 [-FilesOnly] [-Test]
# -Test makes Cofre-Test-Setup.exe, which installs apart from a real Cofre.
param([string]$Flutter = 'C:\dev\flutter\bin\flutter.bat', [switch]$FilesOnly, [switch]$Test)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$version = (Select-String -Path pubspec.yaml -Pattern '^version:\s*([\d.]+)').Matches[0].Groups[1].Value

& $Flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw 'The release build failed.' }

$files = Join-Path $root 'build\installer\files'
if (Test-Path $files) { Remove-Item $files -Recurse -Force }
New-Item -ItemType Directory -Force $files | Out-Null
Copy-Item 'build\windows\x64\runner\Release\*' $files -Recurse
Copy-Item 'extension' $files -Recurse
Copy-Item 'LICENSE' (Join-Path $files 'LICENSE.txt')

# The Visual C++ runtime, so the app also starts on computers without it.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\*.CRT" -Directory | Sort-Object FullName | Select-Object -Last 1
if (-not $crt) { throw 'Visual C++ runtime files not found.' }
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  Copy-Item (Join-Path $crt.FullName $dll) $files
}
if ($FilesOnly) { "Files ready: $files"; return }

$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
  "$env:ProgramFiles\Inno Setup 6\ISCC.exe" | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 is not installed (winget install JRSoftware.InnoSetup).' }
$options = @('/Qp', "/DAppVersion=$version")
if ($Test) { $options += '/DTestBuild' }
& $iscc @options installer\cofre.iss
if ($LASTEXITCODE -ne 0) { throw 'Building the installer failed.' }
Get-Item $(if ($Test) { "build\installer\Cofre-Test-Setup.exe" } else { "build\installer\Cofre-Setup-$version.exe" }) | Select-Object FullName, Length
