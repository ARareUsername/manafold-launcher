<#
.SYNOPSIS
    Removes the Manafold desktop app shortcuts, dedicated Chromium profile,
    and Windows High Performance GPU preference (leaves Ungoogled Chromium installed).
#>

$ErrorActionPreference = "Stop"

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

# Remove dedicated Manafold app data and icon
$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
if (Test-Path -LiteralPath $appDir) {
    Remove-Item -LiteralPath $appDir -Recurse -Force
    Write-Host "==> Removed app profile directory: $appDir" -ForegroundColor Green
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

Write-Host ""
Write-Host "Done! Manafold shortcuts and profile data have been removed." -ForegroundColor Cyan
Write-Host "Ungoogled Chromium was left installed. To uninstall it too, run:"
Write-Host "  winget uninstall eloston.ungoogled-chromium"
