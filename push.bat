@echo off
setlocal EnableExtensions
REM ============================================================================
REM  Sube la imagen XAMPP a Docker Hub como devboxware/xampp
REM  (mismas etiquetas que tomsik68/xampp: VERSION, 8 y latest)
REM
REM  Uso:  doble clic                 (sube la version de abajo)
REM        push.bat 8.4.28            (sube otra version ya compilada)
REM
REM  Antes hay que haber compilado con build.bat (crea la imagen xampp:VERSION).
REM  Si se corta la subida lo reintenta solo; las capas ya subidas no se repiten.
REM  Al terminar avisa con sonido, notificacion de Windows y una ventana.
REM ============================================================================

REM ===== En futuras actualizaciones solo cambia estas lineas =====
set "XAMPP_VERSION=8.5.13"
set "MAJOR=8"
set "REPO=devboxware/xampp"
set "MAX_TRIES=10"
REM ===============================================================

if not "%~1"=="" set "XAMPP_VERSION=%~1"
if not "%~1"=="" for /f "tokens=1 delims=." %%V in ("%~1") do set "MAJOR=%%V"

cd /d "%~dp0"
title Subiendo %REPO%:%XAMPP_VERSION% a Docker Hub

echo ==============================================================
echo   Subiendo XAMPP %XAMPP_VERSION% a Docker Hub
echo   Etiquetas: %REPO%:%XAMPP_VERSION%  %REPO%:%MAJOR%  %REPO%:latest
echo ==============================================================
echo.

REM ---- Docker tiene que estar corriendo ----
docker version >nul 2>&1 || (
    echo ERROR: Docker no esta corriendo. Abre Docker Desktop y vuelve a intentarlo.
    call :notify "ERROR" "Docker no esta corriendo." Error
    pause
    exit /b 1
)

REM ---- La imagen tiene que existir (la crea build.bat) ----
docker image inspect xampp:%XAMPP_VERSION% >nul 2>&1 || (
    echo ERROR: no existe la imagen xampp:%XAMPP_VERSION%.
    echo   Compila primero con:  build.bat %XAMPP_VERSION%
    call :notify "ERROR" "No existe la imagen xampp:%XAMPP_VERSION%. Ejecuta build.bat primero." Error
    pause
    exit /b 1
)

REM ---- Etiquetar igual que tomsik68/xampp ----
docker tag xampp:%XAMPP_VERSION% %REPO%:%XAMPP_VERSION%
docker tag xampp:%XAMPP_VERSION% %REPO%:%MAJOR%
docker tag xampp:%XAMPP_VERSION% %REPO%:latest
echo Etiquetas creadas.
echo.

REM ---- Subir con reintentos (la conexion lenta puede cortar la capa grande) ----
REM La primera sube todas las capas; las otras dos solo el manifiesto (segundos)
call :push_tag %XAMPP_VERSION% || goto push_fail
call :push_tag %MAJOR%         || goto push_fail
call :push_tag latest          || goto push_fail
echo.
echo ==============================================================
echo   LISTO: imagen subida a Docker Hub
echo     https://hub.docker.com/r/%REPO%/tags
echo.
echo   Para usarla:
echo     docker pull %REPO%:%XAMPP_VERSION%
echo ==============================================================
call :notify "Subida terminada" "%REPO%:%XAMPP_VERSION% ya esta en Docker Hub." Info
pause
exit /b 0

:push_fail
echo.
echo ==============================================================
echo   ERROR: no se pudo subir tras %MAX_TRIES% intentos.
echo   - Si dice "denied" o "unauthorized": ejecuta  docker login -u devboxware
echo     y vuelve a lanzar push.bat
echo   - Si es un corte de red: vuelve a lanzar push.bat, continua
echo     donde se quedo.
echo ==============================================================
call :notify "ERROR en la subida" "No se pudo subir %REPO%:%XAMPP_VERSION%. Revisa la consola." Error
pause
exit /b 1

REM ---------------------------------------------------------------------------
REM  :push_tag ETIQUETA  -> docker push con hasta MAX_TRIES reintentos
REM ---------------------------------------------------------------------------
:push_tag
set /a TRY=0
:push_tag_retry
set /a TRY+=1
echo.
echo --- Subiendo %REPO%:%~1  (intento %TRY% de %MAX_TRIES%) ---
docker push %REPO%:%~1
if not errorlevel 1 exit /b 0
if %TRY% geq %MAX_TRIES% exit /b 1
echo La subida se corto. Reintentando en 15 segundos (continua donde se quedo)...
timeout /t 15 /nobreak >nul
goto push_tag_retry
REM ---------------------------------------------------------------------------
REM  :notify "titulo" "mensaje" Info^|Error
REM  Sonido + notificacion de Windows + ventana emergente
REM ---------------------------------------------------------------------------
:notify
powershell -NoProfile -WindowStyle Hidden -Command ^
  "Add-Type -AssemblyName System.Windows.Forms;" ^
  "[System.Media.SystemSounds]::Exclamation.Play();" ^
  "$n = New-Object System.Windows.Forms.NotifyIcon;" ^
  "$n.Icon = [System.Drawing.SystemIcons]::Information;" ^
  "$n.Visible = $true;" ^
  "$n.ShowBalloonTip(10000, '%~1', '%~2', [System.Windows.Forms.ToolTipIcon]::%~3);" ^
  "$mi = if ('%~3' -eq 'Info') { 'Information' } else { 'Error' };" ^
  "[System.Windows.Forms.MessageBox]::Show('%~2', 'push.bat - %~1', 'OK', $mi) | Out-Null;" ^
  "$n.Dispose()"
exit /b 0
