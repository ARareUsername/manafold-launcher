<#
.SYNOPSIS
    Removes the Manafold desktop app shortcuts, dedicated Chromium profile,
    Windows Apps entry, and High Performance GPU preference.
#>
param(
    [switch]$RemoveChromium,
    [switch]$Silent
)

$ErrorActionPreference = "Stop"

# Stop any running Manafold Chromium processes so profile files aren't locked
$running = Get-CimInstance Win32_Process -Filter "Name = 'chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -match "ManafoldApp\\UserData" }
if ($running) {
    Write-Host "==> Closing running Manafold windows..." -ForegroundColor Cyan
    foreach ($proc in $running) {
        Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Milliseconds 500
}

# Remove Desktop and Start Menu shortcuts
$shortcutPaths = @(
    (Join-Path ([Environment]::GetFolderPath("Desktop")) "Manafold.lnk"),
    (Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Manafold.lnk")
)

foreach ($lnkPath in $shortcutPaths) {
    if (Test-Path -LiteralPath $lnkPath) {
        Remove-Item -LiteralPath $lnkPath -Force
        Write-Host "==> Removed shortcut: $lnkPath" -ForegroundColor Green
    }
}

# Remove Ungoogled Chromium entry from Windows Graphics Preferences
$gpuRegPath = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
if (Test-Path -LiteralPath $gpuRegPath) {
    $props = (Get-Item -LiteralPath $gpuRegPath).Property
    foreach ($name in $props) {
        if ($name -match "Chromium\\Application\\chrome\.exe$" -or $name -match "eloston\.ungoogled-chromium.*chrome\.exe$") {
            Remove-ItemProperty -Path $gpuRegPath -Name $name -ErrorAction SilentlyContinue
            Write-Host "==> Removed Windows GPU preference for: $name" -ForegroundColor Green
        }
    }
}

# Remove Windows Installed Apps registry entry
$uninstallKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ManafoldApp"
if (Test-Path -LiteralPath $uninstallKey) {
    Remove-Item -LiteralPath $uninstallKey -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "==> Removed Windows Installed Apps entry." -ForegroundColor Green
}

# Remove dedicated Manafold app data, launcher, and icon
$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
if (Test-Path -LiteralPath $appDir) {
    Remove-Item -LiteralPath $appDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "==> Removed app profile directory: $appDir" -ForegroundColor Green
}

# Optionally uninstall Ungoogled Chromium
$doRemoveChromium = $RemoveChromium.IsPresent
if (-not $doRemoveChromium -and -not $Silent) {
    $reply = Read-Host "Also uninstall Ungoogled Chromium? (y/N)"
    if ($reply -match "^(y|yes)$") {
        $doRemoveChromium = $true
    }
}

if ($doRemoveChromium) {
    Write-Host "==> Uninstalling Ungoogled Chromium via winget..." -ForegroundColor Cyan
    winget uninstall --id eloston.ungoogled-chromium --accept-source-agreements
}

Write-Host ""
Write-Host "Done! Manafold Desktop App has been uninstalled." -ForegroundColor Cyan
