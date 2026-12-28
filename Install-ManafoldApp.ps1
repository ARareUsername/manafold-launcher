<#
.SYNOPSIS
    Installs a standalone, hardware-accelerated Manafold desktop app shortcut
    using Ungoogled Chromium (no admin rights required).
#>
param(
    [string]$Url = "https://playmanafold.com"
)

$ErrorActionPreference = "Stop"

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

# Download favicon.ico and validate ICO header (00 00 01 00)
$iconPath = Join-Path $appDir "manafold.ico"
$iconLocation = "$chromeExe,0"
try {
    $uri = [Uri]$Url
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

# Create Desktop and Start Menu shortcuts
$shortcutArgs = "--app=$Url --user-data-dir=`"$profileDir`" --enable-gpu-rasterization --ignore-gpu-blocklist --use-angle=gl --disable-gpu-vsync"
$workingDir = Split-Path -Path $chromeExe -Parent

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
    $shortcut.TargetPath = $chromeExe
    $shortcut.Arguments = $shortcutArgs
    $shortcut.WorkingDirectory = $workingDir
    $shortcut.IconLocation = $iconLocation
    $shortcut.Description = "Manafold Desktop App (Hardware Accelerated)"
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

Write-Host ""
Write-Host "Done! Launch 'Manafold' from your Desktop or Start Menu." -ForegroundColor Cyan
Write-Host "  URL:     $Url"
Write-Host "  Profile: $profileDir"
Write-Host "  Browser: $chromeExe"
