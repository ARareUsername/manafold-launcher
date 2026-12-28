@echo off
title Manafold Desktop App Installer
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-ManafoldApp.ps1" %*
echo.
pause
