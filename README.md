# Manafold Desktop App (Windows)

A lightweight, portable PowerShell installer that turns [Manafold](https://playmanafold.com) into a standalone, hardware-accelerated Windows desktop app using **Ungoogled Chromium**—with built-in auto-updating.

## What it does
- Installs **Ungoogled Chromium** via `winget` (`eloston.ungoogled-chromium`) if not already installed.
- Creates a dedicated profile (`%LOCALAPPDATA%\ManafoldApp\UserData`) so it stays separate from your main browser.
- Downloads the site icon (`manafold.ico`) with automatic fallback to the Chromium icon.
- Creates **Manafold** shortcuts on your **Desktop** and **Start Menu** that launch silently (no console flash) in borderless `--app=` mode with:
  - `--enable-gpu-rasterization`
  - `--ignore-gpu-blocklist`
  - `--use-angle=gl`
  - `--disable-gpu-vsync`
- Pins Ungoogled Chromium to **High performance (dedicated GPU)** in Windows Graphics Settings (`HKCU\Software\Microsoft\DirectX\UserGpuPreferences`).
- **No admin / UAC rights required.**

## Requirements
- Windows 10 or 11
- `winget` (included by default on modern Windows)

## Install
1. Download `Install-ManafoldApp.ps1`.
2. Right-click `Install-ManafoldApp.ps1` → **Run with PowerShell**, or run in PowerShell:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Install-ManafoldApp.ps1
   ```
3. Launch **Manafold** from your Desktop or Start Menu.

To point it at a different URL:
```powershell
powershell -ExecutionPolicy Bypass -File .\Install-ManafoldApp.ps1 -Url "https://playmanafold.com"
```

## Auto-Updating
The shortcut launches `Launch-Manafold.ps1` silently via `Launch-Manafold.vbs`:
- **Launch flags & URL:** On startup, it checks `config.json` from this GitHub repo (3-second timeout, falls back to your local copy if offline). Any updated GPU flags or URL changes apply automatically.
- **Ungoogled Chromium:** Once every **7 days** (only when Chromium isn't running), it silently runs `winget upgrade --id eloston.ungoogled-chromium`.

To force an immediate update anytime, run `Update-ManafoldApp.ps1`:
```powershell
powershell -ExecutionPolicy Bypass -File .\Update-ManafoldApp.ps1
```

## Uninstall
Open **Windows Settings → Apps → Installed apps**, find **Manafold Desktop App**, and click **Uninstall**.

Or run `Uninstall-ManafoldApp.ps1` directly:
```powershell
powershell -ExecutionPolicy Bypass -File .\Uninstall-ManafoldApp.ps1
```
This closes any running Manafold windows and removes the Desktop/Start Menu shortcuts, `%LOCALAPPDATA%\ManafoldApp`, the Installed Apps entry, and the Windows GPU preference. It will also ask whether you want to uninstall Ungoogled Chromium (or pass `-RemoveChromium`).

## License
[MIT](LICENSE)
