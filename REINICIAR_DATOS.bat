@echo off
chcp 65001 >nul
title Reiniciar datos de la Plataforma PIT ITVER
cd /d "%~dp0"
echo ==========================================================
echo   ATENCION: esto BORRA la base pit_itver y la vuelve a
echo   crear con los datos de demostracion originales.
echo   Todo lo que hayas capturado en esta PC se perdera.
echo ==========================================================
echo.
set /p RESP=Escribe SI (en mayusculas) para continuar: 
if not "%RESP%"=="SI" (
  echo Cancelado. No se borro nada.
  pause
  exit /b 0
)
echo.
echo Cierra la ventana de INICIAR.bat si esta abierta.
node scripts\instalar-local.js --reiniciar
pause
