param(
    [string]$Version = "1.1.1",
    [ValidateSet('dev', 'test', 'stable')][string]$Channel = 'dev'
)
$ErrorActionPreference = 'Stop'

$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $root

$mingw = 'C:\mingw_portable\mingw64\bin'
if (-not (Test-Path (Join-Path $mingw 'g++.exe'))) {
    throw "MinGW g++.exe not found at $mingw."
}
$env:PATH = "$mingw;" + $env:PATH

& (Join-Path $root 'scripts\generate-version.ps1') -Version $Version -Channel $Channel

$lines = New-Object System.Collections.Generic.List[string]
foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $root 'lang') -Filter *.txt | Sort-Object Name)) {
    $lines.Add('@file ' + $file.BaseName)
    $lines.Add([IO.File]::ReadAllText($file.FullName).TrimEnd([char]13, [char]10))
    $lines.Add('')
}
$enc = New-Object System.Text.UTF8Encoding -ArgumentList $false
[IO.File]::WriteAllText((Join-Path $root 'build\languages.txt'), (($lines -join [Environment]::NewLine) + [Environment]::NewLine), $enc)

& (Join-Path $mingw 'windres.exe') -i (Join-Path $root 'res\app.rc') -o (Join-Path $root 'build\app_res.o') --include-dir (Join-Path $root 'res') --include-dir (Join-Path $root 'build')
if ($LASTEXITCODE -ne 0) { throw "windres failed with exit code $LASTEXITCODE." }

$sources = @()
$sources += @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Filter *.cpp | Sort-Object Name | ForEach-Object { $_.FullName })
$sources += @(Get-ChildItem -LiteralPath (Join-Path $root 'src\drivers') -Filter *.cpp | Sort-Object Name | ForEach-Object { $_.FullName })

$gppArgs = @('-std=c++17','-Os','-municode','-mwindows','-static','-s','-ffunction-sections','-fdata-sections','-Wl,--gc-sections','-D_WIN32_WINNT=0x0A00','-DWINVER=0x0A00','-Wall','-Wno-missing-field-initializers')
$gppArgs += $sources
$gppArgs += @((Join-Path $root 'build\app_res.o'),'-o',(Join-Path $root 'BatteryHub.exe'),'-lhid','-lsetupapi','-lcfgmgr32','-lole32','-loleaut32','-lcomctl32','-lgdi32','-lruntimeobject','-lws2_32','-lwinhttp','-lbcrypt','-lversion','-lbluetoothapis','-ld3d11','-ldxgi','-ld2d1','-ldcomp','-ldwmapi')

Write-Host "Compiling BatteryHub.exe ($Version / $Channel)..."
& (Join-Path $mingw 'g++.exe') @gppArgs
if ($LASTEXITCODE -ne 0) { throw "g++ failed with exit code $LASTEXITCODE." }

& (Join-Path $PSScriptRoot 'build-local-gameinput.ps1') -Version $Version
