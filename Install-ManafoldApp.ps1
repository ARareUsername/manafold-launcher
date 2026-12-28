<#
.SYNOPSIS
    Installs a standalone, hardware-accelerated Manafold desktop app shortcut
    using Ungoogled Chromium with automatic flag/browser updates (no admin rights required).
#>
param(
    [string]$Url = ""
)

$ErrorActionPreference = "Stop"
$repoRawBase = "https://raw.githubusercontent.com/ARareUsername/manafold-desktop-app/main"
$defaultUrl = "https://playmanafold.com"
$effectiveUrl = if ($Url) { $Url } else { $defaultUrl }

function Find-UngoogledChromium {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Chromium\Application\chrome.exe"),
        (Join-Path $env:ProgramFiles "Chromium\Application\chrome.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Chromium\Application\chrome.exe")
    )
    foreach ($path in $candidates) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            return $path
        }
    }

    $wingetPkgs = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages"
    if (Test-Path -LiteralPath $wingetPkgs) {
        $match = Get-ChildItem -LiteralPath $wingetPkgs -Directory -Filter "eloston.ungoogled-chromium*" -ErrorAction SilentlyContinue |
            ForEach-Object {
                Get-ChildItem -LiteralPath $_.FullName -Recurse -Filter "chrome.exe" -File -ErrorAction SilentlyContinue
            } |
            Select-Object -First 1
        if ($match) {
            return $match.FullName
        }
    }

    return $null
}

Write-Host "==> Checking for Ungoogled Chromium..." -ForegroundColor Cyan
$chromeExe = Find-UngoogledChromium

if (-not $chromeExe) {
    Write-Host "==> Installing Ungoogled Chromium via winget..." -ForegroundColor Cyan
    winget install --id eloston.ungoogled-chromium --source winget --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) {
        Write-Error "winget failed to install eloston.ungoogled-chromium (exit code $LASTEXITCODE)."
        exit 1
    }
    $chromeExe = Find-UngoogledChromium
}

if (-not $chromeExe) {
    Write-Error "Ungoogled Chromium was installed, but chrome.exe could not be located."
    exit 1
}

Write-Host "==> Found Chromium: $chromeExe" -ForegroundColor Green

# Prepare dedicated app profile directory
$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
$profileDir = Join-Path $appDir "UserData"
New-Item -ItemType Directory -Path $profileDir -Force | Out-Null

# Install config.json and Launch-Manafold.ps1 (prefer local files next to script, else download from GitHub)
$localConfigDest = Join-Path $appDir "config.json"
$localLauncherDest = Join-Path $appDir "Launch-Manafold.ps1"
$scriptDir = $PSScriptRoot

$srcConfig = if ($scriptDir) { Join-Path $scriptDir "config.json" } else { "" }
if ($srcConfig -and (Test-Path -LiteralPath $srcConfig)) {
    Copy-Item -LiteralPath $srcConfig -Destination $localConfigDest -Force
} else {
    try {
        Invoke-WebRequest -Uri "$repoRawBase/config.json" -OutFile $localConfigDest -UseBasicParsing -TimeoutSec 10
    } catch {
        @{
            url   = $effectiveUrl
            flags = @(
                "--enable-gpu-rasterization",
                "--ignore-gpu-blocklist",
                "--use-angle=gl",
                "--disable-gpu-vsync"
            )
        } | ConvertTo-Json | Set-Content -LiteralPath $localConfigDest -Encoding UTF8
    }
}

# If a custom -Url was passed, override url in local config.json
if ($Url) {
    try {
        $cfgObj = Get-Content -LiteralPath $localConfigDest -Raw | ConvertFrom-Json
        $cfgObj.url = $Url
        $cfgObj | ConvertTo-Json | Set-Content -LiteralPath $localConfigDest -Encoding UTF8
    } catch { }
}

$srcLauncher = if ($scriptDir) { Join-Path $scriptDir "Launch-Manafold.ps1" } else { "" }
if ($srcLauncher -and (Test-Path -LiteralPath $srcLauncher)) {
    Copy-Item -LiteralPath $srcLauncher -Destination $localLauncherDest -Force
} else {
    Invoke-WebRequest -Uri "$repoRawBase/Launch-Manafold.ps1" -OutFile $localLauncherDest -UseBasicParsing -TimeoutSec 10
}
Write-Host "==> Installed auto-updating launcher: $localLauncherDest" -ForegroundColor Green

$localUninstallerDest = Join-Path $appDir "Uninstall-ManafoldApp.ps1"
$srcUninstaller = if ($scriptDir) { Join-Path $scriptDir "Uninstall-ManafoldApp.ps1" } else { "" }
if ($srcUninstaller -and (Test-Path -LiteralPath $srcUninstaller)) {
    Copy-Item -LiteralPath $srcUninstaller -Destination $localUninstallerDest -Force
} else {
    Invoke-WebRequest -Uri "$repoRawBase/Uninstall-ManafoldApp.ps1" -OutFile $localUninstallerDest -UseBasicParsing -TimeoutSec 10
}
Write-Host "==> Installed uninstaller: $localUninstallerDest" -ForegroundColor Green

# Write silent VBScript wrapper (no PowerShell console flash on launch)
$vbsPath = Join-Path $appDir "Launch-Manafold.vbs"
$vbsContent = @"
Set shell = CreateObject("WScript.Shell")
shell.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File ""$localLauncherDest""", 0, False
"@
Set-Content -LiteralPath $vbsPath -Value $vbsContent -Encoding ASCII

# Initialize weekly upgrade check timestamp if missing
$stampPath = Join-Path $appDir "last-upgrade-check.txt"
if (-not (Test-Path -LiteralPath $stampPath)) {
    (Get-Date).ToString("o") | Set-Content -LiteralPath $stampPath -Encoding UTF8
}

# Download favicon.ico and validate ICO header (00 00 01 00)
$iconPath = Join-Path $appDir "manafold.ico"
$iconLocation = "$chromeExe,0"
try {
    $uri = [Uri]$effectiveUrl
    $faviconUrl = "$($uri.Scheme)://$($uri.Authority)/favicon.ico"
    Invoke-WebRequest -Uri $faviconUrl -OutFile $iconPath -UseBasicParsing -TimeoutSec 10
    $bytes = [System.IO.File]::ReadAllBytes($iconPath)
    if ($bytes.Length -ge 4 -and $bytes[0] -eq 0 -and $bytes[1] -eq 0 -and $bytes[2] -eq 1 -and $bytes[3] -eq 0) {
        $iconLocation = $iconPath
        Write-Host "==> Downloaded Manafold icon: $iconPath" -ForegroundColor Green
    } else {
        Remove-Item -LiteralPath $iconPath -Force -ErrorAction SilentlyContinue
        Write-Host "==> Favicon is not a valid .ico file; using Chromium icon." -ForegroundColor Yellow
    }
} catch {
    Remove-Item -LiteralPath $iconPath -Force -ErrorAction SilentlyContinue
    Write-Host "==> Could not download favicon.ico; using Chromium icon." -ForegroundColor Yellow
}

# Create Desktop and Start Menu shortcuts pointing to the silent launcher
$wscriptExe = Join-Path $env:SystemRoot "System32\wscript.exe"
$shortcutPaths = @(
    (Join-Path ([Environment]::GetFolderPath("Desktop")) "Manafold.lnk"),
    (Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Manafold.lnk")
)

$wsh = New-Object -ComObject WScript.Shell
foreach ($lnkPath in $shortcutPaths) {
    $lnkDir = Split-Path -Path $lnkPath -Parent
    if (-not (Test-Path -LiteralPath $lnkDir)) {
        New-Item -ItemType Directory -Path $lnkDir -Force | Out-Null
    }
    $shortcut = $wsh.CreateShortcut($lnkPath)
    $shortcut.TargetPath = $wscriptExe
    $shortcut.Arguments = "`"$vbsPath`""
    $shortcut.WorkingDirectory = $appDir
    $shortcut.IconLocation = $iconLocation
    $shortcut.Description = "Manafold Desktop App (Hardware Accelerated, Auto-Updating)"
    $shortcut.Save()
    Write-Host "==> Created shortcut: $lnkPath" -ForegroundColor Green
}

# Pin Ungoogled Chromium to High Performance (dedicated GPU) in Windows Graphics Settings
$gpuRegPath = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
if (-not (Test-Path -LiteralPath $gpuRegPath)) {
    New-Item -Path $gpuRegPath -Force | Out-Null
}
Set-ItemProperty -Path $gpuRegPath -Name $chromeExe -Value "GpuPreference=2;" -Type String
Write-Host "==> Set Windows Graphics Preference to High Performance (dGPU) for Chromium." -ForegroundColor Green

# Register in Windows Settings -> Apps -> Installed apps (per-user, no admin required)
$uninstallKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ManafoldApp"
if (-not (Test-Path -LiteralPath $uninstallKey)) {
    New-Item -Path $uninstallKey -Force | Out-Null
}
Set-ItemProperty -Path $uninstallKey -Name "DisplayName" -Value "Manafold Desktop App" -Type String
Set-ItemProperty -Path $uninstallKey -Name "Publisher" -Value "ARareUsername" -Type String
Set-ItemProperty -Path $uninstallKey -Name "DisplayVersion" -Value "1.0.0" -Type String
Set-ItemProperty -Path $uninstallKey -Name "DisplayIcon" -Value $iconLocation -Type String
Set-ItemProperty -Path $uninstallKey -Name "InstallLocation" -Value $appDir -Type String
Set-ItemProperty -Path $uninstallKey -Name "UninstallString" -Value "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$localUninstallerDest`"" -Type String
Set-ItemProperty -Path $uninstallKey -Name "NoModify" -Value 1 -Type DWord
Set-ItemProperty -Path $uninstallKey -Name "NoRepair" -Value 1 -Type DWord
Write-Host "==> Registered in Windows Settings -> Apps -> Installed apps." -ForegroundColor Green

Write-Host ""
Write-Host "Done! Launch 'Manafold' from your Desktop or Start Menu." -ForegroundColor Cyan
Write-Host "  URL:     $effectiveUrl"
Write-Host "  Profile: $profileDir"
Write-Host "  Browser: $chromeExe"
