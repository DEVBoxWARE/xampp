@echo off
setlocal EnableExtensions
REM ============================================================================
REM  Compila la imagen XAMPP para MikroTik CHR (linux/amd64) -> xampp-VERSION.tar
REM
REM  Uso:  doble clic en este archivo      (usa la version de abajo)
REM        build.bat 8.4.28                (compila otra version sin editar)
REM        build.bat 8.5.13 nocache        (fuerza recompilar todo desde cero)
REM ============================================================================

REM ===== En futuras actualizaciones solo cambia esta linea =====
set "XAMPP_VERSION=8.5.13"
REM =============================================================

if not "%~1"=="" set "XAMPP_VERSION=%~1"
set "CACHE_OPT="
if /i "%~2"=="nocache" set "CACHE_OPT=--no-cache"

cd /d "%~dp0"
set "OUT=xampp-%XAMPP_VERSION%.tar"
set "TAG=xampp:%XAMPP_VERSION%"
set "INSTALLER=xampp-linux-x64-%XAMPP_VERSION%-0-installer.run"
set "DL_DIR=downloads"
set "DL_FILE=%DL_DIR%\%INSTALLER%"
set "DL_URL=https://downloads.sourceforge.net/project/xampp/XAMPP%%20Linux/%XAMPP_VERSION%/%INSTALLER%"
REM Evita el aviso "git was not found" de buildx (es solo informativo)
set "BUILDX_GIT_INFO=0"
title Compilando XAMPP %XAMPP_VERSION% para MikroTik CHR

echo ==============================================================
echo   Compilando XAMPP %XAMPP_VERSION% para MikroTik CHR (amd64)
echo   Salida: %CD%\%OUT%
echo ==============================================================
echo.

REM ---- 1) Descargar el instalador en Windows (una sola vez, con reintentos) ----
if exist "%DL_FILE%" (
    echo Instalador ya descargado: %DL_FILE%
    goto dl_ok
)
if not exist "%DL_DIR%" mkdir "%DL_DIR%"
where curl.exe >nul 2>&1 || (
    echo ERROR: no se encontro curl.exe ^(viene con Windows 10/11^).
    echo   Descarga a mano %DL_URL%
    echo   y guardalo como %CD%\%DL_FILE%
    pause
    exit /b 1
)
echo Descargando %INSTALLER% ...
echo   (si se corta, vuelve a ejecutar: continua donde se quedo)
curl.exe -fL --retry 10 --retry-delay 5 --retry-all-errors -C - -o "%DL_FILE%.part" "%DL_URL%"
if errorlevel 1 (
    echo.
    echo ==============================================================
    echo   ERROR: no se pudo descargar el instalador.
    echo   Si dice 404, la version %XAMPP_VERSION% no existe en SourceForge:
    echo   revisa el numero en https://www.apachefriends.org
    echo   Tambien puedes descargarlo con el navegador y guardarlo como:
    echo   %CD%\%DL_FILE%
    echo ==============================================================
    pause
    exit /b 1
)
move /y "%DL_FILE%.part" "%DL_FILE%" >nul
:dl_ok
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
echo ==============================================================
choice /c SN /m "Continuar de todas formas"
if errorlevel 2 exit /b 1
:mem_ok
echo Iniciando compilacion (puede tardar 5-15 minutos)...
echo.

REM ---- 3) Compilar y cargar la imagen en Docker ----
docker buildx build %CACHE_OPT% --platform linux/amd64 --build-arg XAMPP_VERSION=%XAMPP_VERSION% -t %TAG% --load .
if errorlevel 1 (
    echo.
    echo ==============================================================
    echo   ERROR: la compilacion fallo. Revisa el mensaje de arriba.
    echo   Si es "error reading from server: EOF", reinicia Docker
    echo   Desktop y vuelve a ejecutar build.bat.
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
echo   Subelo al CHR y crealo con:
echo   /container/add file=%OUT% ...
echo ==============================================================
pause
