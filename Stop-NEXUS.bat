@echo off
title Stop NEXUS
echo Stopping Cloudflare Tunnel and NEXUS dev server...
taskkill /f /im cloudflared.exe >nul 2>&1
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='node.exe'\" | Where-Object { $_.CommandLine -like '*vite*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }" >nul 2>&1
echo Done! Both servers stopped.
pause
