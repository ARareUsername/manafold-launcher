# Manafold Desktop App (Windows)

A lightweight, portable PowerShell installer that turns [Manafold](https://playmanafold.com) into a standalone, hardware-accelerated Windows desktop app using **Ungoogled Chromium**.

## What it does
- Installs **Ungoogled Chromium** via `winget` (`eloston.ungoogled-chromium`) if not already installed.
- Creates a dedicated profile (`%LOCALAPPDATA%\ManafoldApp\UserData`) so it stays separate from your main browser.
- Downloads the site icon (`manafold.ico`) with automatic fallback to the Chromium icon.
- Creates **Manafold** shortcuts on your **Desktop** and **Start Menu** launching in borderless `--app=` mode with:
  - `--enable-gpu-rasterization`
  - `--ignore-gpu-blocklist`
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

## Uninstall
Run `Uninstall-ManafoldApp.ps1`:
```powershell
powershell -ExecutionPolicy Bypass -File .\Uninstall-ManafoldApp.ps1
```
This removes the Desktop/Start Menu shortcuts, `%LOCALAPPDATA%\ManafoldApp`, and the Windows GPU preference entry. Ungoogled Chromium is left installed; remove it anytime with:
```powershell
winget uninstall eloston.ungoogled-chromium
```

## License
[MIT](LICENSE)
