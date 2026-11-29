# XAMPP para MikroTik CHR (RouterOS container)

Imagen Docker basada en [tomsik68/docker-xampp](https://github.com/tomsik68/docker-xampp), con:

- **XAMPP para Linux 8.5.13**: PHP 8.5.13, Apache 2.4.71, MariaDB 10.11.19, phpMyAdmin 5.2.3, OpenSSL 3.6.5
- La misma estructura que el original, pero sobre **Debian 13 trixie-slim** (el original usa Debian 12 bookworm-slim): `/opt/lampp`, `/www`, SSH, supervisord, puertos 80/22/3306 y los mismos volúmenes
- **Sin** el aviso de obsolescencia ni el bloqueo del 22 de enero de 2027

## Docker Hub

Imagen publicada como **`devboxware/xampp`**, con las mismas etiquetas que `tomsik68/xampp`:

| Etiqueta | XAMPP / PHP |
|---|---|
| `8.5.13`, `8`, `latest` | 8.5.13 |

Se usa igual que `tomsik68/xampp`:

```
docker run --name myXampp -p 41061:22 -p 41062:80 -d -v ~/my_web_pages:/www devboxware/xampp:8
```

- Tus páginas: http://localhost:41062/www
- Panel de XAMPP: http://localhost:41062/
- phpMyAdmin: http://localhost:41062/phpmyadmin/
- SSH: `ssh root@localhost -p 41061` (contraseña `root`)
- Configuración extra de Apache: monta una carpeta en `/opt/lampp/apache2/conf.d` con archivos `.conf`
- Reiniciar después de cambiar la configuración: `docker exec myXampp /opt/lampp/lampp restart`

### git + Node.js + PM2

La imagen trae **git**, **Node.js 26 LTS**, `npm` y **PM2**. PM2 arranca solo con el contenedor y restaura tus apps:

```
ssh root@IP-DEL-CONTENEDOR
cd /www && git clone https://github.com/USUARIO/REPO.git miapp
cd miapp && npm install
pm2 start app.js --name miapp      # o: pm2 start ecosystem.config.js
pm2 save                           # para que arranque sola al reiniciar el contenedor
pm2 list / pm2 logs miapp
```

El puerto 3000 está expuesto para apps Node. También puedes publicarla por el puerto 80 con Apache, poniendo un `.conf` en `/opt/lampp/apache2/conf.d/` con `ProxyPass "/app/" "http://127.0.0.1:3000/"`.

### Qué se quitó para que pese menos

El instalador (no queda dentro de la imagen), el cliente de Oracle (`oci8` viene desactivado), las librerías estáticas y cabeceras de compilación, los manuales, el gestor gráfico, el desinstalador y `vim` (queda `nano`).

Para subir una versión nueva a Docker Hub: compila con `build.bat` y después haz doble clic en **`push.bat`** (o `push.bat 8.4.28`). Crea las etiquetas `VERSION`, `8` y `latest`, reintenta solo si se corta la subida y te avisa con un sonido y una notificación al terminar. Si dice `denied`, ejecuta antes `docker login -u devboxware`.

## Descargar

Ve a **Releases** y descarga `xampp.tar` (si GitHub Actions está activo en la cuenta) (linux/amd64, formato `docker save`).

## Usar en RouterOS

```
/container/add file=xampp.tar interface=veth-xampp root-dir=xampp/root name=xampp start-on-boot=yes logging=yes
/container/start xampp
```

## Compilar en tu PC (recomendado)

- **Windows:** doble clic en `build.bat` (abre Docker Desktop si está cerrado y espera a que arranque).
- **Linux:** `./build.sh`

El resultado es `xampp-<versión>.tar` en la misma carpeta.

El script primero descarga el instalador de XAMPP (~175 MB) en `downloads\` (solo la primera vez; si se corta, vuelve a ejecutarlo y continúa). Si la descarga es muy lenta puedes bajarlo con el navegador desde SourceForge y dejarlo como `downloads\xampp-linux-x64-<versión>-0-installer.run`.

Para recompilar todo desde cero: `build.bat 8.5.13 nocache`.

### Actualizar a una versión nueva de XAMPP

1. Mira el número nuevo en https://www.apachefriends.org (por ejemplo `8.5.14`).
2. Cambia **una sola línea** en `build.bat` (`set "XAMPP_VERSION=..."`) o en `build.sh` (`XAMPP_VERSION="..."`).
3. Compila otra vez.

También puedes no editar nada y pasar la versión: `build.bat 8.4.28` o `./build.sh 8.4.28`.

## Construir con GitHub Actions

En **Actions → Build xampp.tar → Run workflow** puedes elegir otra versión (por ejemplo `8.4.28` o `8.3.37`). Cada versión se publica como un release propio (`v8.4.28`, etc.).


## Accesos por defecto

| Servicio | Usuario | Contraseña |
|---|---|---|
| SSH | root | root |
| MySQL / phpMyAdmin | root | (vacía) |

No expongas estos puertos a internet. Para poner contraseña a MySQL y phpMyAdmin: `lampp security`.
