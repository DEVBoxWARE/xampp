#!/bin/bash
# ============================================================================
#  Arranque del contenedor (pensado para MikroTik RouterOS / CHR y Docker)
#
#  Variables de entorno opcionales (/container/envs en RouterOS):
#    ROOT_PASSWORD        contrasena SSH de root        (por defecto: root)
#    MYSQL_ROOT_PASSWORD  contrasena de root en MySQL   (por defecto: vacia)
#                         al ponerla, phpMyAdmin pasa a pedir usuario/clave
#    TZ                   zona horaria, ej. America/Mexico_City (sistema + PHP)
# ============================================================================
set -e
LAMPP=/opt/lampp

log() { echo "[entrypoint] $*"; }

# ---- Contrasena de root para SSH ----
if [ -n "${ROOT_PASSWORD:-}" ]; then
    echo "root:${ROOT_PASSWORD}" | chpasswd
    log "contrasena de root (SSH) actualizada desde ROOT_PASSWORD"
fi

# ---- Claves SSH del servidor: unicas por contenedor (se crean la 1a vez) ----
if ! ls /etc/ssh/ssh_host_*_key >/dev/null 2>&1; then
    ssh-keygen -A >/dev/null
    log "claves SSH del servidor generadas"
fi
mkdir -p /run/sshd

# ---- Zona horaria (sistema y PHP) ----
if [ -n "${TZ:-}" ]; then
    if [ -f "/usr/share/zoneinfo/${TZ}" ]; then
        ln -sf "/usr/share/zoneinfo/${TZ}" /etc/localtime
        echo "${TZ}" > /etc/timezone
        sed -i "s|^date.timezone=.*|date.timezone=${TZ}|" "${LAMPP}/etc/php.ini"
        log "zona horaria: ${TZ}"
    else
        log "AVISO: zona horaria desconocida '${TZ}', se ignora"
    fi
fi

# ---- Carpetas montadas vacias (RouterOS no copia el contenido de la imagen) ----
mkdir -p /www "${LAMPP}/apache2/conf.d" "${LAMPP}/var/mysql"
if [ ! -d "${LAMPP}/var/mysql/mysql" ]; then
    log "carpeta de MySQL vacia: copiando la base de datos inicial de XAMPP"
    tar -xzpf /opt/lampp-mysql-default.tgz -C "${LAMPP}/var"
fi
chown -R mysql:mysql "${LAMPP}/var/mysql"

# ---- Limpiar PID viejos de un apagado brusco (si no, no arrancan) ----
rm -f "${LAMPP}"/var/mysql/*.pid "${LAMPP}/logs/httpd.pid" "${LAMPP}/var/proftpd.pid"

exec /usr/bin/supervisord -n -c /etc/supervisor/supervisord.conf
