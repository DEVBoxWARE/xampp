# Debian 13 "trixie" (ultima estable), variante slim = la mas pequena
ARG BASE_DEBIAN=trixie-slim

################################################################################
# XAMPP + SSH (root) + Node.js LTS + PM2, basado en tomsik68/xampp
#
# Los instaladores NO se descargan dentro de Docker: build.bat / build.sh /
# GitHub Actions los dejan antes en downloads/. Aqui se montan solo durante
# la instalacion (RUN --mount), asi NO quedan guardados dentro de la imagen.
################################################################################
FROM debian:${BASE_DEBIAN}
LABEL maintainer="Tomas Jasek<tomsik68 (at) gmail (dot) com>"

# Versiones (las pasan build.bat / build.sh con --build-arg)
ARG XAMPP_VERSION=8.5.13
ARG NODE_VERSION=26.13.1

ENV DEBIAN_FRONTEND=noninteractive \
    PM2_HOME=/root/.pm2

# Set root password to root, format is 'user:password'.
RUN echo 'root:root' | chpasswd

# net-tools: netstat (lo usa lampp). Sin vim (arrastra Python, ~60 MB): queda nano.
RUN apt-get update --fix-missing && \
  apt-get install -y --no-install-recommends ca-certificates curl net-tools \
      openssh-server supervisor nano less && \
  apt-get clean && \
  rm -rf /var/lib/apt/lists/* /usr/share/doc/* /usr/share/man/* /var/cache/debconf/*-old

# ---- XAMPP ----
RUN --mount=type=bind,source=downloads,target=/mnt/dl \
  cp /mnt/dl/xampp-linux-x64-${XAMPP_VERSION}-0-installer.run /tmp/xampp.run && \
  chmod +x /tmp/xampp.run && \
  /tmp/xampp.run --mode unattended && \
  rm -f /tmp/xampp.run && \
  test -x /opt/lampp/lampp && \
  ln -sf /opt/lampp/lampp /usr/bin/lampp && \
  # Enable XAMPP web interface(remove security checks)
  sed -i.bak s'/Require local/Require all granted/g' /opt/lampp/etc/extra/httpd-xampp.conf && \
  # Enable error display in php
  sed -i.bak s'/display_errors=Off/display_errors=On/g' /opt/lampp/etc/php.ini && \
  # Enable includes of several configuration files
  mkdir -p /opt/lampp/apache2/conf.d && \
  echo "IncludeOptional /opt/lampp/apache2/conf.d/*.conf" >> /opt/lampp/etc/httpd.conf && \
  # Create a /www folder and a symbolic link to it in /opt/lampp/htdocs. It'll be accessible via http://localhost:[port]/www/
  mkdir /www && \
  ln -s /www /opt/lampp/htdocs && \
  # ---- Adelgazar XAMPP (nada de esto se usa en un servidor) ----
  # Cliente Oracle (extension oci8 desactivada), librerias estaticas y cabeceras
  # de compilacion, manuales/documentacion, gestor grafico y desinstalador
  rm -rf /opt/lampp/lib/instantclient-* \
         /opt/lampp/include \
         /opt/lampp/manual /opt/lampp/man /opt/lampp/share/man \
         /opt/lampp/share/doc /opt/lampp/share/gtk-doc \
         /opt/lampp/manager-linux-x64.run /opt/lampp/uninstall /opt/lampp/uninstall.dat && \
  find /opt/lampp -type f \( -name '*.a' -o -name '*.la' \) -delete

# ---- Librerias que XAMPP necesita en Debian 13 + git + Node.js LTS + PM2 ----
# libgcrypt20: la necesita PHP de XAMPP (sin ella "lampp start" falla con
#              "XAMPP is currently only availably as 32 bit application")
# libgomp1:    la usa msgmerge de XAMPP
# git:         para clonar tus repositorios de GitHub (https o ssh)
# libatomic1:  la necesita node
RUN --mount=type=bind,source=downloads,target=/mnt/dl \
  apt-get update && \
  apt-get install -y --no-install-recommends libgcrypt20 libgomp1 git libatomic1 && \
  /opt/lampp/bin/php -v && \
  /opt/lampp/bin/httpd -v && \
  git --version && \
  apt-get clean && rm -rf /var/lib/apt/lists/* && \
  tar -xzf /mnt/dl/node-v${NODE_VERSION}-linux-x64.tar.gz -C /usr/local \
      --strip-components=1 --no-same-owner \
      --exclude='*/share/doc' --exclude='*/share/man' --exclude='*/include' \
      --exclude='*/CHANGELOG.md' --exclude='*/README.md' --exclude='*/LICENSE' && \
  node -v && npm -v && \
  npm install -g pm2 && \
  pm2 -v && \
  npm cache clean --force && \
  rm -rf /root/.npm /tmp/*

# ---- SSH: acceso como root con contrasena ----
# Las claves del servidor SSH se borran: cada contenedor genera las suyas
# al arrancar (docker-entrypoint.sh), en vez de compartir las de la imagen.
RUN mkdir -p /run/sshd && \
  sed -ri 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/g' /etc/ssh/sshd_config && \
  mkdir -p /etc/ssh/sshd_config.d && \
  printf 'PermitRootLogin yes\nPasswordAuthentication yes\n' > /etc/ssh/sshd_config.d/00-root.conf && \
  rm -f /etc/ssh/ssh_host_* && \
  # Copia de la base de datos inicial de MySQL, para cuando en RouterOS se
  # monta /opt/lampp/var/mysql en una carpeta vacia (/container/mounts)
  tar -czpf /opt/lampp-mysql-default.tgz -C /opt/lampp/var mysql

# Scripts de arranque y servicios
COPY docker-entrypoint.sh xampp-service.sh pm2-service.sh /usr/local/bin/
RUN cd /usr/local/bin && \
  sed -i 's/\r$//' docker-entrypoint.sh xampp-service.sh pm2-service.sh && \
  chmod +x docker-entrypoint.sh xampp-service.sh pm2-service.sh

# copy supervisor config file to start openssh-server, xampp and pm2
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

VOLUME [ "/var/log/mysql/", "/var/log/apache2/", "/www", "/opt/lampp/apache2/conf.d/" ]

EXPOSE 3306
EXPOSE 22
EXPOSE 80
EXPOSE 3000

STOPSIGNAL SIGTERM
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]