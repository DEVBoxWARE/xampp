#!/bin/bash
# ============================================================================
#  Servicio PM2 para supervisord
#  - Arranca PM2 y restaura las apps guardadas con "pm2 save"
#  - Si el demonio de PM2 muere, sale y supervisord lo vuelve a arrancar
#  - Al parar el contenedor (SIGTERM) para tus apps de forma ordenada
# ============================================================================
export PM2_HOME="${PM2_HOME:-/root/.pm2}"
export HOME=/root
export PATH="/usr/local/bin:${PATH}"
log() { echo "[pm2] $*"; }

stop_all() {
    log "parando apps de PM2..."
    pm2 kill >/dev/null 2>&1
    exit 0
}
trap stop_all TERM INT

if [ -f "${PM2_HOME}/dump.pm2" ]; then
    pm2 resurrect
else
    pm2 ping >/dev/null
    log "PM2 en marcha (sin apps guardadas; usa 'pm2 start ...' y 'pm2 save')"
fi

while true; do
    sleep 15 & wait $!
    # (no se usa "pm2 ping" aqui: arrancaria un demonio nuevo vacio sin avisar)
    PID=$(cat "${PM2_HOME}/pm2.pid" 2>/dev/null)
    if [ -z "${PID}" ] || ! kill -0 "${PID}" 2>/dev/null; then
        log "el demonio de PM2 se ha parado"; exit 1
    fi
done
