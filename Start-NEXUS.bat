@echo off
title NEXUS Launcher
cd /d "C:\Users\olabo\.gemini\antigravity\scratch\nexus-base-operations"

echo Starting NEXUS dev server (http://localhost:3000)...
start "NEXUS Dev Server" cmd /k "npm.cmd run dev"

timeout /t 3 /nobreak >nul

echo Starting Cloudflare Tunnel...
set "CF=cloudflared"
if exist "C:\Program Files (x86)\cloudflared\cloudflared.exe" set "CF=C:\Program Files (x86)\cloudflared\cloudflared.exe"
if exist "C:\Program Files\cloudflared\cloudflared.exe" set "CF=C:\Program Files\cloudflared\cloudflared.exe"

start "NEXUS Tunnel" cmd /k ""%CF%" tunnel --url http://localhost:3000"

echo.
echo Both windows opened!
echo - Local: http://localhost:3000
echo - Shareable HTTPS link: check the "NEXUS Tunnel" window for the trycloudflare.com URL.
echo.
pause
