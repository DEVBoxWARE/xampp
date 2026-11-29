#!/bin/bash
# ============================================================================
#  Servicio XAMPP para supervisord: Apache + MySQL en primer plano
#  - Arranca Apache y MySQL (sin ProFTPD; si lo necesitas: lampp startftp)
#  - Si uno de los dos se cae, lo para todo limpio, sale con error y
#    supervisord vuelve a arrancar el servicio
#  - Al parar el contenedor (SIGTERM) apaga MySQL de forma ordenada
# ============================================================================
LAMPP=/opt/lampp
log() { echo "[xampp] $*"; }

MYSQL_PID="${LAMPP}/var/mysql/$(hostname).pid"
HTTPD_PID="${LAMPP}/logs/httpd.pid"

# Patrones de proceso (Apache de XAMPP aparece como "/opt/lampp/bin/", no
# como "httpd", por eso se busca por la linea de comandos completa)
HTTPD_RE='^/opt/lampp/bin/httpd( |$)'
MYSQLD_RE='^/opt/lampp/sbin/mariadbd( |$)'
SAFE_RE='/opt/lampp/bin/mysqld_safe( |$)'

# Espera hasta N segundos a que no quede ningun proceso que case con el patron
wait_gone() {   # wait_gone <patron> <segundos>
    local i
    for ((i = 0; i < $2; i++)); do
        pgrep -f "$1" >/dev/null || return 0
        sleep 1
    done
    return 1
}

stop_apache() {
    "${LAMPP}/lampp" stopapache >/dev/null 2>&1
    # procesos hijo que hayan quedado (p. ej. si murio el proceso principal)
    pkill -TERM -f "${HTTPD_RE}" 2>/dev/null
    wait_gone "${HTTPD_RE}" 10 || pkill -KILL -f "${HTTPD_RE}" 2>/dev/null
    rm -f "${HTTPD_PID}"
}

stop_mysql() {
    "${LAMPP}/lampp" stopmysql >/dev/null 2>&1
    # mysqld_safe primero (si no, vuelve a lanzar mariadbd); luego apagado
    # ordenado de mariadbd con SIGTERM, esperando a que termine de verdad
    pkill -TERM -f "${SAFE_RE}" 2>/dev/null
    pkill -TERM -f "${MYSQLD_RE}" 2>/dev/null
    if ! wait_gone "${MYSQLD_RE}" 60; then
        log "AVISO: MySQL no se apago en 60 s, se fuerza"
        pkill -KILL -f "${MYSQLD_RE}" 2>/dev/null
    fi
    rm -f "${MYSQL_PID}"
}

stop_all() {
    log "parando Apache y MySQL..."
    stop_apache
    stop_mysql
    log "Apache y MySQL parados"
}

on_term() { stop_all; exit 0; }
trap on_term TERM INT

alive() {   # alive <archivo-pid>
    [ -f "$1" ] && kill -0 "$(cat "$1" 2>/dev/null)" 2>/dev/null
}

# ---- Limpiar restos de un arranque anterior que fallo ----
if pgrep -f "${HTTPD_RE}" >/dev/null || pgrep -f "${MYSQLD_RE}" >/dev/null; then
    log "quedaban procesos de un arranque anterior; limpiando..."
    stop_all
fi

# ---- Arrancar MySQL y esperar a que responda ----
"${LAMPP}/lampp" startmysql || { stop_mysql; sleep 5; exit 1; }
for i in $(seq 1 60); do
    alive "${MYSQL_PID}" && "${LAMPP}/bin/mysqladmin" -uroot --connect-timeout=2 ping >/dev/null 2>&1 && break
    # con contrasena puesta, "ping" responde con error de acceso pero el servidor ya esta arriba
    alive "${MYSQL_PID}" && [ -S "${LAMPP}/var/mysql/mysql.sock" ] && break
    sleep 1
done
alive "${MYSQL_PID}" || { log "MySQL no arranco"; stop_mysql; sleep 5; exit 1; }

# ---- Arrancar Apache ----
"${LAMPP}/lampp" startapache || { log "Apache no arranco"; stop_all; sleep 5; exit 1; }

# ---- Contrasena de root de MySQL (solo la primera vez, si se pidio) ----
if [ -n "${MYSQL_ROOT_PASSWORD:-}" ]; then
    MARK="${LAMPP}/var/mysql/.root-password-set"
    if [ ! -f "${MARK}" ]; then
        PW="${MYSQL_ROOT_PASSWORD//\'/\'\'}"
        HOSTS=$("${LAMPP}/bin/mysql" -uroot -N -e "SELECT host FROM mysql.user WHERE user='root'" 2>/dev/null)
        SQL=""
        for h in ${HOSTS}; do SQL="${SQL}ALTER USER 'root'@'${h}' IDENTIFIED BY '${PW}';"; done
        if [ -n "${SQL}" ] && "${LAMPP}/bin/mysql" -uroot -e "${SQL} FLUSH PRIVILEGES;" 2>/dev/null; then
            touch "${MARK}"
            log "contrasena de root de MySQL establecida desde MYSQL_ROOT_PASSWORD"
        else
            log "AVISO: no se pudo cambiar la contrasena de root de MySQL"
        fi
    fi
    # phpMyAdmin: pedir usuario/contrasena en vez de entrar solo como root
    PMA="${LAMPP}/phpmyadmin/config.inc.php"
    if grep -q "'auth_type'\] = 'config'" "${PMA}"; then
        sed -i "s/'auth_type'\] = 'config'/'auth_type'] = 'cookie'/" "${PMA}"
        echo "\$cfg['blowfish_secret'] = '$(head -c 24 /dev/urandom | base64 | tr -d '\n' | tr '/+' '_-')';" >> "${PMA}"
        log "phpMyAdmin ahora pide usuario y contrasena"
    fi
fi

log "Apache y MySQL en marcha"

# ---- Vigilar: si Apache o MySQL mueren, parar todo limpio y salir ----
while true; do
    sleep 10 & wait $!
    if ! alive "${HTTPD_PID}"; then
        log "Apache se ha parado; reiniciando el servicio"
        stop_all; exit 1
    fi
    if ! alive "${MYSQL_PID}"; then
        log "MySQL se ha parado; reiniciando el servicio"
        stop_all; exit 1
    fi
done
