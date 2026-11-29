#!/usr/bin/env bash
# ============================================================================
#  Compila la imagen XAMPP para MikroTik CHR (linux/amd64) -> xampp-VERSION.tar
#
#  Uso:   ./build.sh                 (usa la version de abajo)
#         ./build.sh 8.4.28          (compila otra version sin editar el archivo)
#         ./build.sh 8.5.13 nocache  (fuerza recompilar todo desde cero)
# ============================================================================

# ===== En futuras actualizaciones solo cambia esta linea =====
XAMPP_VERSION="8.5.13"
NODE_VERSION="26.13.1"
# =============================================================

set -euo pipefail
[ -n "${1:-}" ] && XAMPP_VERSION="$1"
CACHE_OPT=()
[ "${2:-}" = "nocache" ] && CACHE_OPT=(--no-cache)

cd "$(dirname "$(readlink -f "$0")")"
OUT="xampp-${XAMPP_VERSION}.tar"
TAG="xampp:${XAMPP_VERSION}"
INSTALLER="xampp-linux-x64-${XAMPP_VERSION}-0-installer.run"
DL_FILE="downloads/${INSTALLER}"
DL_URL="https://downloads.sourceforge.net/project/xampp/XAMPP%20Linux/${XAMPP_VERSION}/${INSTALLER}"
NODE_FILE="node-v${NODE_VERSION}-linux-x64.tar.gz"
NODE_URL="https://nodejs.org/dist/v${NODE_VERSION}/${NODE_FILE}"
export BUILDX_GIT_INFO=0

echo "=============================================================="
echo "  Compilando XAMPP ${XAMPP_VERSION} para MikroTik CHR (amd64)"
echo "  Salida: $(pwd)/${OUT}"
echo "=============================================================="

# 1) Descargar el instalador fuera de Docker (una vez, con reintentos/reanudar)
if [ -f "${DL_FILE}" ]; then
    echo "Instalador ya descargado: ${DL_FILE}"
else
    mkdir -p downloads
    echo "Descargando ${INSTALLER} ..."
    if ! curl -fL --retry 10 --retry-delay 5 --retry-all-errors -C - -o "${DL_FILE}.part" "${DL_URL}"; then
        echo "ERROR: no se pudo descargar ${DL_URL}"
        echo "  Si es 404, la version ${XAMPP_VERSION} no existe: revisa https://www.apachefriends.org"
        exit 1
    fi
    mv "${DL_FILE}.part" "${DL_FILE}"
fi

if [ ! -f "downloads/${NODE_FILE}" ]; then
    echo "Descargando ${NODE_FILE} ..."
    curl -fL --retry 10 --retry-delay 5 --retry-all-errors -C - -o "downloads/${NODE_FILE}.part" "${NODE_URL}"
    mv "downloads/${NODE_FILE}.part" "downloads/${NODE_FILE}"
fi

if ! docker info >/dev/null 2>&1; then
    echo "ERROR: Docker no responde."
    echo "  - Arrancalo con:  sudo systemctl start docker"
    echo "  - O ejecuta este script con sudo si tu usuario no esta en el grupo docker."
    exit 1
fi

START=$(date +%s)

# 2) Compilar y cargar en Docker
if docker buildx version >/dev/null 2>&1; then
    docker buildx build "${CACHE_OPT[@]}" --platform linux/amd64 --provenance=false --sbom=false \
        --build-arg XAMPP_VERSION="${XAMPP_VERSION}" --build-arg NODE_VERSION="${NODE_VERSION}" \
        -t "${TAG}" --load .
else
    echo "(buildx no disponible, usando docker build)"
    docker build "${CACHE_OPT[@]}" --platform linux/amd64 \
        --build-arg XAMPP_VERSION="${XAMPP_VERSION}" --build-arg NODE_VERSION="${NODE_VERSION}" \
        -t "${TAG}" .
fi

# 3) Exportar (formato docker save, para RouterOS)
docker save "${TAG}" -o "${OUT}"

echo
echo "=============================================================="
echo "  LISTO en $(( ($(date +%s) - START) / 60 )) min"
echo "  Archivo: ${OUT} ($(du -h "${OUT}" | cut -f1))"
echo "  SHA256:  $(sha256sum "${OUT}" | cut -d' ' -f1)"
echo
echo "  Subelo al CHR y crealo con:"
echo "  /container/add file=${OUT} ..."
echo "=============================================================="
