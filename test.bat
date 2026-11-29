@echo off
setlocal EnableExtensions
REM ============================================================================
REM  Prueba la imagen xampp:VERSION antes de subirla con push.bat
REM  Uso:  doble clic   o   test.bat 8.4.28
REM ============================================================================
set "XAMPP_VERSION=8.5.13"
if not "%~1"=="" set "XAMPP_VERSION=%~1"
set "IMG=xampp:%XAMPP_VERSION%"
set "PORT=41062"
set "FAIL=0"
cd /d "%~dp0"
title Probando %IMG%

docker image inspect %IMG% >nul 2>&1 || (
    echo ERROR: no existe %IMG%. Ejecuta primero build.bat %XAMPP_VERSION%
    pause & exit /b 1
)

docker rm -f xampp-test >nul 2>&1
docker run -d --name xampp-test -p %PORT%:80 %IMG% >nul || (echo ERROR: no arranca el contenedor & set "FAIL=1" & goto fin)

echo Esperando a que arranque Apache...
set /a T=0
:espera
timeout /t 3 /nobreak >nul
set /a T+=1
curl.exe -fsS -o nul http://localhost:%PORT%/ 2>nul && goto arrancado
if %T% lss 40 goto espera
echo ERROR: Apache no respondio en 2 minutos
set "FAIL=1"
echo.
echo ===== Diagnostico: salida de lampp start =====
docker exec xampp-test /opt/lampp/lampp start
echo ===== Librerias que faltan en PHP =====
docker exec xampp-test bash -c "LD_LIBRARY_PATH=/opt/lampp/lib ldd /opt/lampp/bin/php-* /opt/lampp/modules/libphp.so 2>/dev/null | grep 'not found' || echo ninguna"
goto fin
:arrancado
timeout /t 8 /nobreak >nul

echo.
echo ===== Sistema base =====
docker exec xampp-test bash -c "grep PRETTY_NAME /etc/os-release"
echo ===== Versiones =====
docker exec xampp-test /opt/lampp/bin/php -v | findstr /b "PHP"            || set "FAIL=1"
docker exec xampp-test /opt/lampp/bin/httpd -v | findstr /b "Server"       || set "FAIL=1"
docker exec xampp-test /opt/lampp/bin/mysql -uroot -N -e "SELECT VERSION();" 2>nul || set "FAIL=1"
echo ===== Servicios =====
docker exec xampp-test bash -c "pgrep -x sshd >/dev/null && echo 'SSH: OK'"        || set "FAIL=1"
docker exec xampp-test bash -c "netstat -tln | grep -q ':3306 ' && echo 'MySQL 3306: OK'" || set "FAIL=1"
echo ===== Node.js + PM2 =====
docker exec xampp-test node -v   || set "FAIL=1"
docker exec xampp-test npm -v    || set "FAIL=1"
docker exec xampp-test pm2 -v    || set "FAIL=1"
docker exec xampp-test bash -c "echo 'require(\"http\").createServer((q,r)=>r.end(\"NODE OK\")).listen(3000)' > /tmp/app.js && pm2 start /tmp/app.js --name prueba >/dev/null && sleep 3 && curl -fsS http://localhost:3000/ && echo && pm2 delete prueba >/dev/null" || set "FAIL=1"
echo ===== git =====
docker exec xampp-test git --version || set "FAIL=1"
docker exec xampp-test bash -c "git ls-remote https://github.com/git/git.git HEAD >/dev/null && echo 'GitHub HTTPS: OK'" || set "FAIL=1"
echo ===== SSH root =====
docker exec xampp-test bash -c "grep -h '^PermitRootLogin' /etc/ssh/sshd_config.d/*.conf /etc/ssh/sshd_config | head -1"
echo ===== Web =====
docker exec xampp-test bash -c "echo '<?php echo \"OK\";' > /www/__test.php"
for %%U in (/ /dashboard/ /phpmyadmin/ /www/__test.php) do (
    curl.exe -fsS -o nul -w "%%U -> %%{http_code}\n" http://localhost:%PORT%%%U || set "FAIL=1"
)

echo ===== Reinicio del contenedor (parada ordenada, como /container/stop) =====
docker restart -t 90 xampp-test >nul
set /a T=0
:espera2
timeout /t 2 /nobreak >nul
set /a T+=1
curl.exe -fsS -o nul http://localhost:%PORT%/dashboard/ 2>nul && goto reinicio_ok
if %T% lss 45 goto espera2
echo ERROR: Apache no volvio tras reiniciar el contenedor & set "FAIL=1" & goto fin
:reinicio_ok
echo Reinicio: OK
docker exec xampp-test bash -c "grep -h 'Shutdown complete' /opt/lampp/var/mysql/*.err | tail -1 | grep -q . && echo 'MySQL se apago de forma ordenada: OK'" || set "FAIL=1"

:finecho.
echo ===== Ultimas lineas del log =====
docker logs --tail 8 xampp-test 2>&1
docker rm -f xampp-test >nul 2>&1

if "%FAIL%"=="0" (
    echo.
    echo ==============================================================
    echo   TODO OK: %IMG% funciona. Ya puedes ejecutar push.bat
    echo ==============================================================
    call :notify "Prueba OK" "%IMG% funciona. Ya puedes ejecutar push.bat" Info
) else (
    echo.
    echo ==============================================================
    echo   FALLO: algo no funciona en %IMG%. NO la subas todavia.
    echo   Copia lo de arriba y pasamelo.
    echo ==============================================================
    call :notify "Prueba FALLIDA" "Algo no funciona en %IMG%. Revisa la consola." Error
)
pause
exit /b %FAIL%

:notify
powershell -NoProfile -WindowStyle Hidden -Command ^
  "Add-Type -AssemblyName System.Windows.Forms;" ^
  "[System.Media.SystemSounds]::Exclamation.Play();" ^
  "$n = New-Object System.Windows.Forms.NotifyIcon;" ^
  "$n.Icon = [System.Drawing.SystemIcons]::Information;" ^
  "$n.Visible = $true;" ^
  "$n.ShowBalloonTip(10000, '%~1', '%~2', [System.Windows.Forms.ToolTipIcon]::%~3);" ^
  "$mi = if ('%~3' -eq 'Info') { 'Information' } else { 'Error' };" ^
  "[System.Windows.Forms.MessageBox]::Show('%~2', 'test.bat - %~1', 'OK', $mi) | Out-Null;" ^
  "$n.Dispose()"
exit /b 0
