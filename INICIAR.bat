@echo off
chcp 65001 >nul
title Plataforma PIT ITVER - NO CIERRES ESTA VENTANA
cd /d "%~dp0"

if not exist .env goto sinEnv
where node >nul 2>nul
if errorlevel 1 goto sinNode

node scripts\puerto.js app
if not errorlevel 1 goto yaAbierta

node scripts\puerto.js bd
if errorlevel 1 goto sinPostgres

echo ==========================================================
echo   Plataforma PIT ITVER encendida. El navegador se abrira
echo   solo en unos segundos (http://localhost:3000).
echo   Deja esta ventana ABIERTA mientras uses la plataforma.
echo   Para apagarla: cierra esta ventana (o Ctrl + C).
echo ==========================================================
start "" /b powershell -NoProfile -WindowStyle Hidden -Command "Start-Sleep -Seconds 4; Start-Process 'http://localhost:3000'"
node server\src\server.js
echo.
echo La plataforma se detuvo. Si fue por un error, lee el mensaje de arriba.
pause
exit /b 0

:yaAbierta
echo La plataforma ya estaba encendida en otra ventana. Abriendo el navegador...
start "" http://localhost:3000
timeout /t 3 >nul
exit /b 0

:sinEnv
echo [X] Falta el archivo .env. Primero ejecuta INSTALAR.bat
pause
exit /b 1

:sinNode
echo [X] No se encontro Node.js. Instalalo desde https://nodejs.org y reinicia la PC.
pause
exit /b 1

:sinPostgres
echo [X] PostgreSQL no esta encendido.
echo     Tecla Windows, escribe "Servicios", busca "postgresql-x64-..." y pulsa "Iniciar".
pause
exit /b 1
