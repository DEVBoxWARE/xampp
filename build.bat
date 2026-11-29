@echo off
setlocal EnableExtensions
REM ============================================================================
REM  Compila la imagen XAMPP + SSH + Node.js + PM2 para MikroTik CHR (amd64)
REM  -> imagen xampp:VERSION  y  archivo xampp-VERSION.tar
REM
REM  Uso:  doble clic en este archivo      (usa las versiones de abajo)
REM        build.bat 8.4.28                (compila otra version de XAMPP)
REM        build.bat 8.5.13 nocache        (fuerza recompilar todo desde cero)
REM ============================================================================

REM ===== En futuras actualizaciones solo cambia estas lineas =====
set "XAMPP_VERSION=8.5.13"
set "NODE_VERSION=26.13.1"
REM   XAMPP: https://www.apachefriends.org   Node LTS: https://nodejs.org
REM ===============================================================

if not "%~1"=="" set "XAMPP_VERSION=%~1"
set "CACHE_OPT="
if /i "%~2"=="nocache" set "CACHE_OPT=--no-cache"

cd /d "%~dp0"
set "OUT=xampp-%XAMPP_VERSION%.tar"
set "TAG=xampp:%XAMPP_VERSION%"
set "DL_DIR=downloads"
set "XAMPP_FILE=xampp-linux-x64-%XAMPP_VERSION%-0-installer.run"
set "XAMPP_URL=https://downloads.sourceforge.net/project/xampp/XAMPP%%20Linux/%XAMPP_VERSION%/%XAMPP_FILE%"
set "NODE_FILE=node-v%NODE_VERSION%-linux-x64.tar.gz"
set "NODE_URL=https://nodejs.org/dist/v%NODE_VERSION%/%NODE_FILE%"
REM Evita el aviso "git was not found" de buildx (es solo informativo)
set "BUILDX_GIT_INFO=0"
title Compilando XAMPP %XAMPP_VERSION% + Node %NODE_VERSION%

echo ==============================================================
echo   Compilando XAMPP %XAMPP_VERSION% + Node.js %NODE_VERSION% + PM2
echo   para MikroTik CHR (amd64)
echo   Salida: %CD%\%OUT%
echo ==============================================================
echo.

REM ---- 1) Descargar instaladores en Windows (una sola vez, con reintentos) ----
where curl.exe >nul 2>&1 || (
    echo ERROR: no se encontro curl.exe ^(viene con Windows 10/11^).
    pause
    exit /b 1
)
if not exist "%DL_DIR%" mkdir "%DL_DIR%"
call :download XAMPP_URL "%XAMPP_FILE%" || goto dl_fail
call :download NODE_URL "%NODE_FILE%" || goto dl_fail
echo.

REM ---- 2) Comprobar Docker; si no responde, abrir Docker Desktop y esperar ----
docker version >nul 2>&1 && goto docker_ok

echo Docker no esta corriendo. Abriendo Docker Desktop...
if exist "%ProgramFiles%\Docker\Docker\Docker Desktop.exe" (
    start "" "%ProgramFiles%\Docker\Docker\Docker Desktop.exe"
) else (
    docker desktop start >nul 2>&1
)

set /a TRIES=0
:wait_docker
timeout /t 5 /nobreak >nul
set /a TRIES+=1
docker version >nul 2>&1 && goto docker_ok
echo   Esperando a Docker... (%TRIES%/36)
if %TRIES% lss 36 goto wait_docker

echo.
echo ERROR: Docker no arranco en 3 minutos.
echo   Abre Docker Desktop a mano, espera "Engine running" y vuelve a ejecutar.
echo   Si no arranca: PowerShell como administrador ^> wsl --update ^> reiniciar.
pause
exit /b 1

:docker_ok
echo Docker OK.

REM ---- Memoria: si Windows se queda sin memoria, la VM de Docker (WSL) se
REM ---- reinicia en mitad del instalador y aparece "error reading from server: EOF"
set "FREE_MB="
for /f %%M in ('powershell -NoProfile -Command "[int]((Get-CimInstance Win32_OperatingSystem).FreeVirtualMemory/1024)"') do set "FREE_MB=%%M"
if not defined FREE_MB goto mem_ok
if %FREE_MB% geq 4096 goto mem_ok
echo.
echo ==============================================================
echo   AVISO: Windows solo tiene %FREE_MB% MB de memoria libre
echo   (RAM + archivo de paginacion). Se necesitan unos 4096 MB.
echo   Con tan poca memoria la VM de Docker se cae y la compilacion
echo   falla con "error reading from server: EOF".
echo.
echo   Cierra programas (Chrome, Discord, Telegram, VS Code...) o
echo   agranda el archivo de paginacion, y vuelve a intentarlo.
echo   Recomendado: responder N.
echo ==============================================================
choice /c SN /m "Continuar de todas formas"
if errorlevel 2 exit /b 1
:mem_ok
echo Iniciando compilacion (puede tardar 5-15 minutos)...
echo.

REM ---- 3) Compilar y cargar la imagen en Docker ----
docker buildx build %CACHE_OPT% --platform linux/amd64 --provenance=false --sbom=false --build-arg XAMPP_VERSION=%XAMPP_VERSION% --build-arg NODE_VERSION=%NODE_VERSION% -t %TAG% --load .
if errorlevel 1 (
    echo.
    echo ==============================================================
    echo   ERROR: la compilacion fallo. Revisa el mensaje de arriba.
    echo   Si es "error reading from server: EOF" es falta de memoria:
    echo   cierra programas, reinicia Docker Desktop y vuelve a intentarlo.
    echo ==============================================================
    pause
    exit /b 1
)

REM ---- 4) Exportar a .tar (formato docker save, para RouterOS) ----
echo.
echo Exportando %OUT% ...
docker save --platform linux/amd64 %TAG% -o "%OUT%"
if errorlevel 1 (
    echo ERROR: docker save fallo.
    pause
    exit /b 1
)

for %%A in ("%OUT%") do set "SIZE_B=%%~zA"
set /a SIZE_MB=%SIZE_B:~0,-6% 2>nul
echo.
echo ==============================================================
echo   LISTO: %OUT%  (~%SIZE_MB% MB)
echo.
echo   SHA256:
certutil -hashfile "%OUT%" SHA256 | findstr /v ":"
echo.
echo   Siguiente paso: test.bat  y despues  push.bat
echo ==============================================================
pause
exit /b 0

:dl_fail
echo.
echo ==============================================================
echo   ERROR: no se pudo descargar un instalador.
echo   Si dice 404, el numero de version no existe: revisalo en
echo   https://www.apachefriends.org  o  https://nodejs.org
echo   Tambien puedes descargarlo con el navegador y dejarlo en:
echo   %CD%\%DL_DIR%\
echo ==============================================================
pause
exit /b 1

REM ---------------------------------------------------------------------------
REM  :download NOMBRE_VARIABLE_URL "archivo" -> downloads\archivo (reanudable)
REM ---------------------------------------------------------------------------
:download
setlocal EnableDelayedExpansion
set "DL_URL=!%~1!"
if exist "%DL_DIR%\%~2" (
    echo Ya descargado: %DL_DIR%\%~2
    exit /b 0
)
echo Descargando %~2 ...
echo   (si se corta, vuelve a ejecutar: continua donde se quedo)
curl.exe -fL --retry 10 --retry-delay 5 --retry-all-errors -C - -o "%DL_DIR%\%~2.part" "!DL_URL!"
if errorlevel 1 exit /b 1
move /y "%DL_DIR%\%~2.part" "%DL_DIR%\%~2" >nul
exit /b 0
