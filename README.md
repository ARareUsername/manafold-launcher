# Manafold Desktop App (Windows)

A lightweight, portable installer that turns [Manafold](https://playmanafold.com) into a standalone, hardware-accelerated Windows desktop app—with a double-click installer, browser picker, layered config overrides, auto-updating flags, and native Windows Uninstall.

## Install (Recommended)
1. Download **`ManafoldApp-Windows.zip`** from the [latest Release (`v1.1.0`)](https://github.com/ARareUsername/manafold-desktop-app/releases/latest) and extract it.
2. Double-click **`Install-Manafold.bat`**.
3. Pick your browser (**Ungoogled Chromium** is recommended so GPU pinning doesn't affect your daily browser; **Chrome**, **Edge**, and **Brave** are also supported if already installed).
4. Launch **Manafold** from your Desktop or Start Menu.

> **No admin / UAC rights required.** If `winget` is missing or fails when installing Ungoogled Chromium, the installer automatically falls back to downloading the latest `x64` release from `ungoogled-software/ungoogled-chromium-windows`.

### Alternative: Single-file PowerShell install
```powershell
powershell -ExecutionPolicy Bypass -File .\Install-ManafoldApp.ps1
```

## What it does
- Launches in borderless `--app=` mode with a dedicated profile (`%LOCALAPPDATA%\ManafoldApp\UserData`).
- Sets the Manafold icon and a dedicated Windows taskbar `AppUserModelID` so it groups like a real app.
- Applies hardware-acceleration and motion flags from `config.json`:
  - `--enable-gpu-rasterization`
  - `--ignore-gpu-blocklist`
  - `--force-prefers-no-reduced-motion`
- Automatically pins **Ungoogled Chromium** to **High performance (dGPU)** in Windows Graphics Settings (for **Chrome/Edge/Brave**, asks before pinning since it affects all windows of that browser).
- Writes a small rolling log to `%LOCALAPPDATA%\ManafoldApp\manafold.log` for easy troubleshooting.

## Auto-Updating & Custom Overrides
- **Launch flags & URL:** On startup, `Launch-Manafold.ps1` silently syncs `config.json` via the GitHub API (3s timeout, falls back to local copy if offline).
- **Browser updates:** Once every **7 days** (only when Ungoogled Chromium isn't running), it silently runs `winget upgrade --id eloston.ungoogled-chromium`.
- **Manual update:** Run `Update-ManafoldApp.ps1` anytime to force an immediate update.
- **Custom overrides:** Create `%LOCALAPPDATA%\ManafoldApp\user-config.json` to keep personal tweaks across updates:
  ```json
  {
    "url": "https://playmanafold.com",
    "extraFlags": [],
    "disableFlags": [],
    "autoUpdate": true
  }
  ```

## Uninstall
Open **Windows Settings → Apps → Installed apps**, find **Manafold Desktop App**, and click **Uninstall** (or run `Uninstall-ManafoldApp.ps1`).

It closes any running Manafold windows, removes shortcuts, `%LOCALAPPDATA%\ManafoldApp`, the Installed Apps entry, and the GPU preference (only if set by the installer). If you chose Ungoogled Chromium, it also asks whether to remove it (never touches Chrome/Edge/Brave).

## Disclaimer
This is an unofficial, community-made launcher for [Manafold](https://playmanafold.com) (created by Irontree Design / Jacob Irontree, LLC). It is not affiliated with, endorsed by, or sponsored by Manafold or Wizards of the Coast. This repository does not include or redistribute any Manafold code or assets—it simply launches `https://playmanafold.com` in a Chromium-based browser in standalone app mode.

## License
[MIT](LICENSE)
