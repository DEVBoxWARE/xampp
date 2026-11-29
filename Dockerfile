# Global args
# Debian 13 "trixie" (ultima estable), variante slim = la mas pequena
ARG BASE_DEBIAN=trixie-slim

################################################################################
# XAMPP image
#
# El instalador NO se descarga dentro de Docker (los mirrors de SourceForge son
# muy lentos desde BuildKit y la conexion se corta con "error reading from
# server: EOF"). build.bat / build.sh / GitHub Actions lo descargan antes en
# downloads/ y aqui solo se copia.
################################################################################
FROM debian:${BASE_DEBIAN}
LABEL maintainer="Tomas Jasek<tomsik68 (at) gmail (dot) com>"

# Version de XAMPP para Linux (la pasan build.bat / build.sh con --build-arg).
ARG XAMPP_VERSION=8.5.13

ENV DEBIAN_FRONTEND=noninteractive

# Set root password to root, format is 'user:password'.
RUN echo 'root:root' | chpasswd

# See https://docs.docker.com/develop/develop-images/instructions/#apt-get for apt-get guidelines
RUN apt-get update --fix-missing && \
  # net-tools provides netstat command for xampp
  apt-get install -y --no-install-recommends curl net-tools openssh-server \
      supervisor nano vim less && \
  rm -rf /var/lib/apt/lists/*

COPY downloads/xampp-linux-x64-${XAMPP_VERSION}-0-installer.run /xampp-linux-installer.run
RUN chmod +x /xampp-linux-installer.run && \
  /xampp-linux-installer.run --mode unattended && \
  test -x /opt/lampp/lampp && \
  # Delete the installer after it's done to make the resulting image smaller
  rm /xampp-linux-installer.run && \
  ln -sf /opt/lampp/lampp /usr/bin/lampp && \
  # Enable XAMPP web interface(remove security checks)
  sed -i.bak s'/Require local/Require all granted/g' /opt/lampp/etc/extra/httpd-xampp.conf && \
  # Enable error display in php
  sed -i.bak s'/display_errors=Off/display_errors=On/g' /opt/lampp/etc/php.ini && \
  # Enable includes of several configuration files
  mkdir -p /opt/lampp/apache2/conf.d && \
  echo "IncludeOptional /opt/lampp/apache2/conf.d/*.conf" >> /opt/lampp/etc/httpd.conf && \
  # Create a /www folder and a symbolic link to it in /opt/lampp/htdocs. It'll be accessible via http://localhost:[port]/www/
  # This is convenient because it doesn't interfere with xampp, phpmyadmin or other tools in /opt/lampp/htdocs
  mkdir /www && \
  ln -s /www /opt/lampp/htdocs && \
  # SSH server
  mkdir -p /var/run/sshd && \
  # Allow root login via password
  sed -ri 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/g' /etc/ssh/sshd_config

# copy supervisor config file to start openssh-server
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

VOLUME [ "/var/log/mysql/", "/var/log/apache2/", "/www", "/opt/lampp/apache2/conf.d/" ]

EXPOSE 3306
EXPOSE 22
EXPOSE 80

CMD ["/usr/bin/supervisord", "-n"]
