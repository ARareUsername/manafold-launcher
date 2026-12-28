<#
.SYNOPSIS
    Manually updates Manafold launcher config/script from GitHub and upgrades
    Ungoogled Chromium via winget.
#>

$ErrorActionPreference = "Stop"

$repoRawBase = "https://raw.githubusercontent.com/ARareUsername/manafold-desktop-app/main"
$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
$stampPath = Join-Path $appDir "last-upgrade-check.txt"

New-Item -ItemType Directory -Path $appDir -Force | Out-Null

Write-Host "==> Updating config.json, Launch-Manafold.ps1, and Uninstall-ManafoldApp.ps1 from GitHub..." -ForegroundColor Cyan
Invoke-WebRequest -Uri "$repoRawBase/config.json" -OutFile (Join-Path $appDir "config.json") -UseBasicParsing -TimeoutSec 10
Invoke-WebRequest -Uri "$repoRawBase/Launch-Manafold.ps1" -OutFile (Join-Path $appDir "Launch-Manafold.ps1") -UseBasicParsing -TimeoutSec 10
Invoke-WebRequest -Uri "$repoRawBase/Uninstall-ManafoldApp.ps1" -OutFile (Join-Path $appDir "Uninstall-ManafoldApp.ps1") -UseBasicParsing -TimeoutSec 10
Write-Host "==> Launcher files updated." -ForegroundColor Green

Write-Host "==> Checking for Ungoogled Chromium updates via winget..." -ForegroundColor Cyan
winget upgrade --id eloston.ungoogled-chromium --source winget --accept-package-agreements --accept-source-agreements
(Get-Date).ToString("o") | Set-Content -LiteralPath $stampPath -Encoding UTF8

Write-Host ""
Write-Host "Done! Manafold Desktop App is up to date." -ForegroundColor Cyan
