<#
.SYNOPSIS
    Launches Manafold with data-only GitHub config sync, layered user-config.json
    overrides, weekly Ungoogled Chromium updates, and rolling diagnostics logging.
#>

$ErrorActionPreference = "SilentlyContinue"

$repoApiUrl = "https://api.github.com/repos/ARareUsername/manafold-desktop-app/contents/config.json"
$repoRawBase = "https://raw.githubusercontent.com/ARareUsername/manafold-desktop-app/main"
$appDir = Join-Path $env:LOCALAPPDATA "ManafoldApp"
$profileDir = Join-Path $appDir "UserData"
$statePath = Join-Path $appDir "install-state.json"
$configPath = Join-Path $appDir "config.json"
$userConfigPath = Join-Path $appDir "user-config.json"
$stampPath = Join-Path $appDir "last-upgrade-check.txt"
$logPath = Join-Path $appDir "manafold.log"

New-Item -ItemType Directory -Path $profileDir -Force | Out-Null

function Write-Log([string]$Message) {
    try {
        if ((Test-Path -LiteralPath $logPath) -and ((Get-Item -LiteralPath $logPath).Length -gt 204800)) {
            $tail = Get-Content -LiteralPath $logPath -Tail 200
            Set-Content -LiteralPath $logPath -Value $tail -Encoding UTF8
        }
        $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        Add-Content -LiteralPath $logPath -Value "[$ts] $Message" -Encoding UTF8
    } catch { }
}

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

# Load install-state.json
$browserType = "ungoogled-chromium"
$browserExe = $null
$gpuPinned = $true

if (Test-Path -LiteralPath $statePath) {
    try {
        $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
        if ($state.browserType) { $browserType = [string]$state.browserType }
        if ($state.browserExe) { $browserExe = [string]$state.browserExe }
        if ($null -ne $state.gpuPinned) { $gpuPinned = [bool]$state.gpuPinned }
    } catch {
        Write-Log "WARN: Failed to parse install-state.json: $($_.Exception.Message)"
    }
}

if (-not $browserExe -or -not (Test-Path -LiteralPath $browserExe)) {
    $browserExe = Find-UngoogledChromium
}

if (-not $browserExe) {
    Write-Log "ERROR: Browser executable not found for type '$browserType'."
    exit 1
}

# Load optional user-config.json overrides
$autoUpdate = $true
$userUrl = $null
$extraFlags = @()
$disableFlags = @()

if (Test-Path -LiteralPath $userConfigPath) {
    try {
        $u = Get-Content -LiteralPath $userConfigPath -Raw | ConvertFrom-Json
        if ($null -ne $u.autoUpdate) { $autoUpdate = [bool]$u.autoUpdate }
        if ($u.url -is [string] -and $u.url -like "https://*") { $userUrl = $u.url }
        if ($u.extraFlags) {
            $extraFlags = @($u.extraFlags | Where-Object { $_ -is [string] -and $_.StartsWith("--") })
        }
        if ($u.disableFlags) {
            $disableFlags = @($u.disableFlags | Where-Object { $_ -is [string] -and $_.StartsWith("--") })
        }
    } catch {
        Write-Log "WARN: Failed to parse user-config.json: $($_.Exception.Message)"
    }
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

# Load local config.json
if (Test-Path -LiteralPath $configPath) {
    try {
        $local = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
        if ($local.url -and $local.url -like "https://*" -and $local.flags) {
            $validFlags = @($local.flags | Where-Object { $_ -is [string] -and $_.StartsWith("--") })
            if ($validFlags.Count -gt 0) {
                $cfg = [PSCustomObject]@{ url = $local.url; flags = $validFlags }
            }
        }
    } catch {
        Write-Log "WARN: Failed to parse local config.json: $($_.Exception.Message)"
    }
}

# Sync latest config.json from GitHub if autoUpdate is enabled
if ($autoUpdate) {
    $remote = $null
    try {
        $remote = Invoke-RestMethod `
            -Uri $repoApiUrl `
            -Headers @{ "Accept" = "application/vnd.github.raw"; "User-Agent" = "ManafoldApp" } `
            -TimeoutSec 3 -UseBasicParsing
        Write-Log "Synced config.json via GitHub API."
    } catch {
        try {
            $remote = Invoke-RestMethod -Uri "$repoRawBase/config.json" -TimeoutSec 3 -UseBasicParsing
            Write-Log "Synced config.json via raw.githubusercontent.com fallback."
        } catch {
            Write-Log "Offline or GitHub unreachable; using local config.json."
        }
    }
    if ($remote -and $remote.url -and $remote.url -like "https://*" -and $remote.flags) {
        $validFlags = @($remote.flags | Where-Object { $_ -is [string] -and $_.StartsWith("--") })
        if ($validFlags.Count -gt 0) {
            $cfg = [PSCustomObject]@{ url = $remote.url; flags = $validFlags }
            $cfg | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
        }
    }

    # Weekly silent Ungoogled Chromium upgrade (only when it isn't running)
    if ($browserType -eq "ungoogled-chromium" -and (Get-Command winget -ErrorAction SilentlyContinue)) {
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
                Write-Log "Running weekly silent winget upgrade for eloston.ungoogled-chromium."
                winget upgrade --id eloston.ungoogled-chromium --source winget --silent --accept-package-agreements --accept-source-agreements 2>&1 | Out-Null
                (Get-Date).ToString("o") | Set-Content -LiteralPath $stampPath -Encoding UTF8
            }
        }
    }
}

# Apply layered user-config overrides
$finalUrl = if ($userUrl) { $userUrl } else { $cfg.url }
$mergedFlags = @()
foreach ($f in ($cfg.flags + $extraFlags)) {
    if ($f -and ($disableFlags -notcontains $f) -and ($mergedFlags -notcontains $f)) {
        $mergedFlags += $f
    }
}

# Ensure High Performance GPU preference only if pinned during install
if ($gpuPinned) {
    $gpuRegPath = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
    if (-not (Test-Path -LiteralPath $gpuRegPath)) {
        New-Item -Path $gpuRegPath -Force | Out-Null
    }
    Set-ItemProperty -Path $gpuRegPath -Name $browserExe -Value "GpuPreference=2;" -Type String
}

# Launch Manafold in standalone app mode
$argList = @("--app=$finalUrl", "--user-data-dir=`"$profileDir`"") + $mergedFlags
Write-Log "Launching $browserType ($finalUrl) with flags: $($mergedFlags -join ' ')"
Start-Process -FilePath $browserExe -ArgumentList $argList -WorkingDirectory (Split-Path -Path $browserExe -Parent)
