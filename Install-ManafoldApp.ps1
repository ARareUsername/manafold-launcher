<#
.SYNOPSIS
    Installs a standalone, hardware-accelerated Manafold desktop app shortcut
    with browser selection, winget/GitHub fallback, layered config overrides,
    taskbar grouping, diagnostics logging, and native Windows Uninstall (no admin required).
#>
param(
    [string]$Url = "",
    [string]$Browser = "",
    [switch]$NonInteractive
)

$ErrorActionPreference = "Stop"
$appVersion = "1.1.0"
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

function Find-ExistingBrowser([string[]]$Candidates) {
    foreach ($path in $Candidates) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            return $path
        }
    }
    return $null
}

function Install-UngoogledChromiumWithFallback {
    $hasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)
    if ($hasWinget) {
        Write-Host "==> Installing Ungoogled Chromium via winget..." -ForegroundColor Cyan
        winget install --id eloston.ungoogled-chromium --source winget --accept-package-agreements --accept-source-agreements
        $exe = Find-UngoogledChromium
        if ($LASTEXITCODE -eq 0 -and $exe) {
            return $exe
        }
        Write-Host "==> winget install did not complete cleanly; trying direct GitHub Release download..." -ForegroundColor Yellow
    } else {
        Write-Host "==> winget not found; downloading Ungoogled Chromium directly from GitHub Releases..." -ForegroundColor Yellow
    }

    $tempInstaller = Join-Path $env:TEMP "ungoogled-chromium-installer.exe"
    try {
        $release = Invoke-RestMethod `
            -Uri "https://api.github.com/repos/ungoogled-software/ungoogled-chromium-windows/releases/latest" `
            -Headers @{ "User-Agent" = "ManafoldApp" } `
            -TimeoutSec 15 -UseBasicParsing
        $asset = $release.assets | Where-Object { $_.name -like "*_installer_x64.exe" } | Select-Object -First 1
        if (-not $asset) {
            throw "No *_installer_x64.exe asset found in latest release."
        }
        Write-Host "==> Downloading $($asset.name)..." -ForegroundColor Cyan
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tempInstaller -UseBasicParsing -TimeoutSec 120
        Write-Host "==> Running installer..." -ForegroundColor Cyan
        Start-Process -FilePath $tempInstaller -Wait
        Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
        return (Find-UngoogledChromium)
    } catch {
        Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
        Write-Host "==> Automatic fallback failed: $($_.Exception.Message)" -ForegroundColor Red
        return $null
    }
}

function Set-ShortcutAppUserModelId([string]$LnkPath, [string]$AppId) {
    try {
        if (-not ("Manafold.ShortcutHelper" -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

namespace Manafold {
    [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
    class ShellLink {}

    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
    interface IPropertyStore {
        int GetCount(out uint cProps);
        int GetAt(uint iProp, out PROPERTYKEY pkey);
        int GetValue(ref PROPERTYKEY key, out PROPVARIANT pv);
        int SetValue(ref PROPERTYKEY key, ref PROPVARIANT pv);
        int Commit();
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    struct PROPERTYKEY {
        public Guid fmtid;
        public uint pid;
    }

    [StructLayout(LayoutKind.Explicit)]
    struct PROPVARIANT {
        [FieldOffset(0)] public ushort vt;
        [FieldOffset(8)] public IntPtr ptr;
    }

    public static class ShortcutHelper {
        [DllImport("ole32.dll")]
        static extern int PropVariantClear(ref PROPVARIANT pvar);

        public static void SetAppUserModelId(string lnkPath, string appId) {
            var link = new ShellLink();
            ((IPersistFile)link).Load(lnkPath, 2); // STGM_READWRITE
            var store = (IPropertyStore)link;
            var key = new PROPERTYKEY {
                fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"),
                pid = 5 // System.AppUserModel.ID
            };
            var pv = new PROPVARIANT {
                vt = 31, // VT_LPWSTR
                ptr = Marshal.StringToCoTaskMemUni(appId)
            };
            try {
                Marshal.ThrowExceptionForHR(store.SetValue(ref key, ref pv));
                Marshal.ThrowExceptionForHR(store.Commit());
                ((IPersistFile)link).Save(lnkPath, true);
            } finally {
                PropVariantClear(ref pv);
            }
        }
    }
}
"@
        }
        [Manafold.ShortcutHelper]::SetAppUserModelId($LnkPath, $AppId)
    } catch {
        Write-Host "==> Note: Could not set taskbar AppUserModelID ($($_.Exception.Message))." -ForegroundColor DarkGray
    }
}

# Detect available browsers
$ungExe = Find-UngoogledChromium
$chromePath = Find-ExistingBrowser @(
    (Join-Path $env:ProgramFiles "Google\Chrome\Application\chrome.exe"),
    (Join-Path ${env:ProgramFiles(x86)} "Google\Chrome\Application\chrome.exe"),
    (Join-Path $env:LOCALAPPDATA "Google\Chrome\Application\chrome.exe")
)
$edgePath = Find-ExistingBrowser @(
    (Join-Path ${env:ProgramFiles(x86)} "Microsoft\Edge\Application\msedge.exe"),
    (Join-Path $env:ProgramFiles "Microsoft\Edge\Application\msedge.exe")
)
$bravePath = Find-ExistingBrowser @(
    (Join-Path $env:ProgramFiles "BraveSoftware\Brave-Browser\Application\brave.exe"),
    (Join-Path $env:LOCALAPPDATA "BraveSoftware\Brave-Browser\Application\brave.exe")
)

$options = @(
    [PSCustomObject]@{
        Type  = "ungoogled-chromium"
        Label = "Ungoogled Chromium" + $(if ($ungExe) { " (installed, recommended)" } else { " (recommended - will install)" })
        Path  = $ungExe
    }
)
if ($chromePath) {
    $options += [PSCustomObject]@{ Type = "chrome"; Label = "Google Chrome (installed)"; Path = $chromePath }
}
if ($edgePath) {
    $options += [PSCustomObject]@{ Type = "edge"; Label = "Microsoft Edge (installed)"; Path = $edgePath }
}
if ($bravePath) {
    $options += [PSCustomObject]@{ Type = "brave"; Label = "Brave (installed)"; Path = $bravePath }
}

$selected = $null
if ($Browser) {
    $selected = $options | Where-Object { $_.Type -eq $Browser } | Select-Object -First 1
    if (-not $selected) {
        Write-Error "Requested browser '$Browser' was not found. Available: $(($options.Type) -join ', ')"
        exit 1
    }
} elseif ($NonInteractive -or $options.Count -eq 1) {
    $selected = $options[0]
} else {
    Write-Host "==> Choose a browser runtime for Manafold:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $options.Count; $i++) {
        Write-Host "  [$($i + 1)] $($options[$i].Label)"
    }
    $choice = Read-Host "Enter choice [1-$($options.Count)] (default 1)"
    $idx = 0
    if ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $options.Count) {
        $selected = $options[$idx - 1]
    } else {
        $selected = $options[0]
    }
}

$browserType = $selected.Type
$browserExe = $selected.Path

if ($browserType -eq "ungoogled-chromium" -and -not $browserExe) {
    $browserExe = Install-UngoogledChromiumWithFallback
    if (-not $browserExe) {
        Write-Host ""
        Write-Host "Could not automatically install Ungoogled Chromium." -ForegroundColor Red
        Write-Host "Download it manually from:"
        Write-Host "  https://github.com/ungoogled-software/ungoogled-chromium-windows/releases/latest"
        exit 1
    }
}

Write-Host "==> Using $browserType ($browserExe)" -ForegroundColor Green

# Prepare dedicated app profile directory
$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
$profileDir = Join-Path $appDir "UserData"
New-Item -ItemType Directory -Path $profileDir -Force | Out-Null

# Smart dGPU pinning
$gpuPinned = $false
if ($browserType -eq "ungoogled-chromium") {
    $gpuPinned = $true
} elseif (-not $NonInteractive) {
    Write-Host ""
    Write-Host "Note: Pinning $($selected.Label) to your dedicated GPU affects all windows of that browser (may reduce laptop battery life)." -ForegroundColor Yellow
    $pinReply = Read-Host "Pin $browserType to High Performance GPU (dGPU)? (y/N)"
    if ($pinReply -match "^(y|yes)$") {
        $gpuPinned = $true
    }
}

if ($gpuPinned) {
    $gpuRegPath = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
    if (-not (Test-Path -LiteralPath $gpuRegPath)) {
        New-Item -Path $gpuRegPath -Force | Out-Null
    }
    Set-ItemProperty -Path $gpuRegPath -Name $browserExe -Value "GpuPreference=2;" -Type String
    Write-Host "==> Set Windows Graphics Preference to High Performance (dGPU) for $browserType." -ForegroundColor Green
}

# Save install-state.json
$statePath = Join-Path $appDir "install-state.json"
[PSCustomObject]@{
    browserType = $browserType
    browserExe  = $browserExe
    gpuPinned   = $gpuPinned
    version     = $appVersion
    installedAt = (Get-Date).ToString("o")
} | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8

# Install config.json, Launch-Manafold.ps1, Uninstall-ManafoldApp.ps1
$scriptDir = $PSScriptRoot
$localConfigDest = Join-Path $appDir "config.json"
$srcConfig = if ($scriptDir) { Join-Path $scriptDir "config.json" } else { "" }
if ($srcConfig -and (Test-Path -LiteralPath $srcConfig)) {
    Copy-Item -LiteralPath $srcConfig -Destination $localConfigDest -Force
} else {
    try {
        Invoke-WebRequest -Uri "$repoRawBase/config.json" -OutFile $localConfigDest -UseBasicParsing -TimeoutSec 10
    } catch {
        @{
            url   = $defaultUrl
            flags = @(
                "--enable-gpu-rasterization",
                "--ignore-gpu-blocklist",
                "--force-prefers-no-reduced-motion"
            )
        } | ConvertTo-Json | Set-Content -LiteralPath $localConfigDest -Encoding UTF8
    }
}

# Preserve custom -Url inside user-config.json so GitHub config.json updates never wipe it
if ($Url) {
    $userCfgPath = Join-Path $appDir "user-config.json"
    $userCfg = @{}
    if (Test-Path -LiteralPath $userCfgPath) {
        try {
            $parsed = Get-Content -LiteralPath $userCfgPath -Raw | ConvertFrom-Json
            foreach ($p in $parsed.PSObject.Properties) { $userCfg[$p.Name] = $p.Value }
        } catch { }
    }
    $userCfg["url"] = $Url
    $userCfg | ConvertTo-Json | Set-Content -LiteralPath $userCfgPath -Encoding UTF8
}

$localLauncherDest = Join-Path $appDir "Launch-Manafold.ps1"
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
$iconLocation = "$browserExe,0"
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
        Write-Host "==> Favicon is not a valid .ico file; using browser icon." -ForegroundColor Yellow
    }
} catch {
    Remove-Item -LiteralPath $iconPath -Force -ErrorAction SilentlyContinue
    Write-Host "==> Could not download favicon.ico; using browser icon." -ForegroundColor Yellow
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
    Set-ShortcutAppUserModelId -LnkPath $lnkPath -AppId "ARareUsername.ManafoldDesktopApp"
    Write-Host "==> Created shortcut: $lnkPath" -ForegroundColor Green
}

# Register in Windows Settings -> Apps -> Installed apps (per-user, no admin required)
$uninstallKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ManafoldApp"
if (-not (Test-Path -LiteralPath $uninstallKey)) {
    New-Item -Path $uninstallKey -Force | Out-Null
}
Set-ItemProperty -Path $uninstallKey -Name "DisplayName" -Value "Manafold Desktop App" -Type String
Set-ItemProperty -Path $uninstallKey -Name "Publisher" -Value "ARareUsername" -Type String
Set-ItemProperty -Path $uninstallKey -Name "DisplayVersion" -Value $appVersion -Type String
Set-ItemProperty -Path $uninstallKey -Name "DisplayIcon" -Value $iconLocation -Type String
Set-ItemProperty -Path $uninstallKey -Name "InstallLocation" -Value $appDir -Type String
Set-ItemProperty -Path $uninstallKey -Name "UninstallString" -Value "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$localUninstallerDest`"" -Type String
Set-ItemProperty -Path $uninstallKey -Name "NoModify" -Value 1 -Type DWord
Set-ItemProperty -Path $uninstallKey -Name "NoRepair" -Value 1 -Type DWord
Write-Host "==> Registered in Windows Settings -> Apps -> Installed apps (v$appVersion)." -ForegroundColor Green

Write-Host ""
Write-Host "Done! Launch 'Manafold' from your Desktop or Start Menu." -ForegroundColor Cyan
Write-Host "  URL:     $effectiveUrl"
Write-Host "  Browser: $browserType ($browserExe)"
Write-Host "  Profile: $profileDir"
