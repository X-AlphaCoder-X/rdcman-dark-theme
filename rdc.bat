@echo off
title RDCMan color
rem Starts Set-RdcmanTreeColor.ps1 (same folder) and keeps this window open,
rem even if PowerShell hits an error before the script itself starts.
rem Full path: a bare "powershell.exe" is looked for in this folder first (Downloads, say), before Windows.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NoExit -ExecutionPolicy Bypass -File "%~dp0Set-RdcmanTreeColor.ps1" %*
echo.
echo PowerShell ended (exit code %errorlevel%).
pause