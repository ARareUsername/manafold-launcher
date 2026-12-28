<#
.SYNOPSIS
    Launches Manafold in Ungoogled Chromium, syncing latest launch flags/URL
    from GitHub and checking weekly for Chromium updates.
#>

$ErrorActionPreference = "SilentlyContinue"

$repoRawBase = "https://raw.githubusercontent.com/ARareUsername/manafold-desktop-app/main"
$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
$profileDir = Join-Path $appDir "UserData"
$configPath = Join-Path $appDir "config.json"
$stampPath = Join-Path $appDir "last-upgrade-check.txt"

New-Item -ItemType Directory -Path $profileDir -Force | Out-Null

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

# Default fallback config
$cfg = [PSCustomObject]@{
    url   = "https://playmanafold.com"
    flags = @(
        "--enable-gpu-rasterization",
        "--ignore-gpu-blocklist",
        "--force-prefers-no-reduced-motion"
    )
}

# Load local config.json if present
if (Test-Path -LiteralPath $configPath) {
    try {
        $local = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
        if ($local.url -and $local.url -like "https://*" -and $local.flags) {
            $validFlags = @($local.flags | Where-Object { $_ -is [string] -and $_.StartsWith("--") })
            if ($validFlags.Count -gt 0) {
                $cfg = [PSCustomObject]@{
                    url   = $local.url
                    flags = $validFlags
                }
            }
        }
    } catch { }
}

# Try fetching latest config.json via GitHub API (bypasses 5-min raw CDN cache), falling back to raw URL
$remote = $null
try {
    $remote = Invoke-RestMethod `
        -Uri "https://api.github.com/repos/ARareUsername/manafold-desktop-app/contents/config.json" `
        -Headers @{ "Accept" = "application/vnd.github.raw"; "User-Agent" = "ManafoldApp" } `
        -TimeoutSec 3 -UseBasicParsing
} catch {
    try {
        $remote = Invoke-RestMethod -Uri "$repoRawBase/config.json" -TimeoutSec 3 -UseBasicParsing
    } catch { }
}
if ($remote -and $remote.url -and $remote.url -like "https://*" -and $remote.flags) {
    $validFlags = @($remote.flags | Where-Object { $_ -is [string] -and $_.StartsWith("--") })
    if ($validFlags.Count -gt 0) {
        $cfg = [PSCustomObject]@{
            url   = $remote.url
            flags = $validFlags
        }
        $cfg | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
    }
}

# Weekly silent Ungoogled Chromium upgrade (only when Chromium isn't running)
$shouldCheckUpgrade = $true
if (Test-Path -LiteralPath $stampPath) {
    try {
        $lastCheck = [DateTime]::Parse((Get-Content -LiteralPath $stampPath -Raw).Trim())
        if (((Get-Date) - $lastCheck).TotalDays -lt 7) {
            $shouldCheckUpgrade = $false
        }
    } catch { }
}

if ($shouldCheckUpgrade) {
    $running = Get-Process -Name "chrome" -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -match "Chromium\\Application\\chrome\.exe$" -or $_.Path -match "eloston\.ungoogled-chromium" }
    if (-not $running) {
        winget upgrade --id eloston.ungoogled-chromium --source winget --silent --accept-package-agreements --accept-source-agreements 2>&1 | Out-Null
        (Get-Date).ToString("o") | Set-Content -LiteralPath $stampPath -Encoding UTF8
    }
}

# Locate Ungoogled Chromium and ensure High Performance GPU preference
$chromeExe = Find-UngoogledChromium
if (-not $chromeExe) {
    exit 1
}

$gpuRegPath = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
if (-not (Test-Path -LiteralPath $gpuRegPath)) {
    New-Item -Path $gpuRegPath -Force | Out-Null
}
Set-ItemProperty -Path $gpuRegPath -Name $chromeExe -Value "GpuPreference=2;" -Type String

# Launch Manafold in standalone app mode
$argList = @("--app=$($cfg.url)", "--user-data-dir=`"$profileDir`"") + $cfg.flags
Start-Process -FilePath $chromeExe -ArgumentList $argList -WorkingDirectory (Split-Path -Path $chromeExe -Parent)
