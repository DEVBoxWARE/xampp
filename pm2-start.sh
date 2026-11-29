#!/bin/bash
# Arranca el demonio de PM2 y restaura las apps guardadas con "pm2 save".
# Si todavia no hay nada guardado, solo deja PM2 arrancado.
export PM2_HOME="${PM2_HOME:-/root/.pm2}"
export PATH="/usr/local/bin:$PATH"

if [ -f "$PM2_HOME/dump.pm2" ]; then
    pm2 resurrect
else
    pm2 ping
fi
exit 0
