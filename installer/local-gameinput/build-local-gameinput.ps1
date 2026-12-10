param([string]$Version = "1.1.1")
$ErrorActionPreference = "Stop"

$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $root
& (Join-Path $root 'scripts\verify-windows-version.ps1') -ExpectedVersion $Version

if (-not (Test-Path (Join-Path $root 'BatteryHub.exe'))) {
    throw "Build BatteryHub.exe first (MinGW build)."
}

$iscc = Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 7\ISCC.exe'
if (-not (Test-Path $iscc)) {
    $iscc = foreach ($v in 7, 6) {
        foreach ($base in ${env:ProgramFiles(x86)}, $env:ProgramFiles, "$env:LOCALAPPDATA\Programs") {
            Join-Path $base "Inno Setup $v\ISCC.exe"
        }
    }
    $iscc = $iscc | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $iscc) { throw "Inno Setup not found." }

New-Item -ItemType Directory -Force (Join-Path $root 'dist') | Out-Null
& $iscc "/DAppVersion=$Version" (Join-Path $PSScriptRoot 'BatteryHub-local-gameinput.iss')
if ($LASTEXITCODE -ne 0) { throw "ISCC failed with exit code $LASTEXITCODE." }

$setupName = "BatteryHub-GameInputLocal-Setup-$Version-nohsc.exe"
$setup = Join-Path $root "dist\$setupName"
if (-not (Test-Path $setup)) { throw "Expected setup was not produced: $setup" }

$hash = (Get-FileHash $setup -Algorithm SHA256).Hash.ToLowerInvariant()
$sumFile = Join-Path $root "dist\SHA256SUMS-gameinput-nohsc.txt"
[IO.File]::WriteAllText($sumFile, "$hash  $setupName`n", (New-Object Text.UTF8Encoding($false)))

Write-Host "Done: dist\$setupName"
Write-Host "SHA256: $hash"
