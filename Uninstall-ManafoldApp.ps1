<#
.SYNOPSIS
    Removes the Manafold desktop app shortcuts, dedicated profile,
    Windows Apps entry, and High Performance GPU preference (if set by installer).
#>
param(
    [switch]$RemoveChromium,
    [switch]$Silent
)

$ErrorActionPreference = "Stop"

$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
$statePath = Join-Path $appDir "install-state.json"

$browserType = "ungoogled-chromium"
$browserExe = $null
$gpuPinned = $null

if (Test-Path -LiteralPath $statePath) {
    try {
        $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
        if ($state.browserType) { $browserType = [string]$state.browserType }
        if ($state.browserExe) { $browserExe = [string]$state.browserExe }
        if ($null -ne $state.gpuPinned) { $gpuPinned = [bool]$state.gpuPinned }
    } catch { }
}

# Stop any running Manafold browser processes so profile files aren't locked
$running = Get-CimInstance Win32_Process -Filter "Name = 'chrome.exe' OR Name = 'msedge.exe' OR Name = 'brave.exe'" -ErrorAction SilentlyContinue |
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

# Remove Windows Graphics Preference only if we set it
$gpuRegPath = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
if (Test-Path -LiteralPath $gpuRegPath) {
    if ($gpuPinned -eq $true -and $browserExe) {
        Remove-ItemProperty -Path $gpuRegPath -Name $browserExe -ErrorAction SilentlyContinue
        Write-Host "==> Removed Windows GPU preference for: $browserExe" -ForegroundColor Green
    } elseif ($null -eq $gpuPinned) {
        $props = (Get-Item -LiteralPath $gpuRegPath).Property
        foreach ($name in $props) {
            if ($name -match "Chromium\\Application\\chrome\.exe$" -or $name -match "eloston\.ungoogled-chromium.*chrome\.exe$") {
                Remove-ItemProperty -Path $gpuRegPath -Name $name -ErrorAction SilentlyContinue
                Write-Host "==> Removed Windows GPU preference for: $name" -ForegroundColor Green
            }
        }
    }
}

# Remove Windows Installed Apps registry entry
$uninstallKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ManafoldApp"
if (Test-Path -LiteralPath $uninstallKey) {
    Remove-Item -LiteralPath $uninstallKey -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "==> Removed Windows Installed Apps entry." -ForegroundColor Green
}

# Remove dedicated Manafold app data, launcher, log, and icon
if (Test-Path -LiteralPath $appDir) {
    Remove-Item -LiteralPath $appDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "==> Removed app profile directory: $appDir" -ForegroundColor Green
}

# Only offer to remove Ungoogled Chromium (never Chrome/Edge/Brave)
if ($browserType -eq "ungoogled-chromium") {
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
}

Write-Host ""
Write-Host "Done! Manafold Desktop App has been uninstalled." -ForegroundColor Cyan
