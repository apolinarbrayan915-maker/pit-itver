@echo off
chcp 65001 >nul
title Instalar Plataforma PIT ITVER
cd /d "%~dp0"
echo ==========================================================
echo    Instalacion de la Plataforma PIT ITVER (copia local)
echo ==========================================================
echo.

where node >nul 2>nul
if errorlevel 1 goto sinNode
for /f "delims=" %%v in ('node -v') do echo [ok] Node.js %%v encontrado.

node scripts\puerto.js bd
if errorlevel 1 goto sinPostgres
echo [ok] PostgreSQL responde.

:dependencias

if exist node_modules\express\package.json goto instalar
echo.
echo Instalando las librerias de la plataforma (necesita internet, solo esta vez)...
call npm install --omit=dev --no-audit --no-fund
if errorlevel 1 goto errorNpm

:instalar
echo.
echo Ahora escribe los datos de PostgreSQL. Presiona Enter para aceptar
echo lo que esta entre [corchetes]. La contrasena es la que elegiste al
echo instalar PostgreSQL (mientras la escribes se ven asteriscos).
echo.
node scripts\instalar-local.js %*
if errorlevel 1 goto fallo
echo.
echo ==========================================================
echo   LISTO. Ahora abre la plataforma con doble clic en
echo   INICIAR.bat
echo ==========================================================
pause
exit /b 0

:sinNode
echo [X] No se encontro Node.js.
echo     Descargalo de https://nodejs.org (boton "LTS"), instalalo,
echo     REINICIA la computadora y vuelve a abrir INSTALAR.bat.
pause
exit /b 1

:sinPostgres
echo [X] PostgreSQL no responde en el puerto 5432.
echo     1. Si no lo has instalado: https://www.postgresql.org/download/windows/
echo     2. Si ya esta instalado: tecla Windows, escribe "Servicios", busca
echo        "postgresql-x64-..." y pulsa "Iniciar". Luego vuelve a abrir este archivo.
echo     3. Si lo instalaste en OTRO puerto (por ejemplo 5433), puedes continuar
echo        y escribir ese puerto cuando te lo pregunte.
echo.
choice /c SN /m "Continuar de todos modos"
if errorlevel 2 exit /b 1
goto dependencias

:errorNpm
echo [X] No se pudieron descargar las librerias. Revisa la conexion a internet.
pause
exit /b 1

:fallo
echo.
echo [X] La instalacion no termino. Lee el mensaje de arriba y consulta
echo     la seccion "Problemas comunes" del manual.
pause
exit /b 1
