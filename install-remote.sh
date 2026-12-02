#!/usr/bin/env bash
# ============================================================================
#  LICHT PANEL v3.2 - install-remote.sh
#  Instalador remoto en UNA LINEA, estilo Golbert, SIN llave ni licencia.
#
#  Uso (como root, en Termius, en una VPS limpia con Ubuntu 24.04):
#    apt update -y && apt install -y wget curl unzip git && \
#    wget -O install-remote.sh https://raw.githubusercontent.com/<USUARIO>/licht-panel/main/install-remote.sh && \
#    chmod +x install-remote.sh && ./install-remote.sh
#
#  ANTES de usarlo, Fernando tiene que crear su propio repo publico
#  en GitHub llamado "licht-panel", subir ahi el contenido de la
#  carpeta feerlicht-panel-v3/ (panel.sh, install.sh, README.md y
#  core/), y reemplazar <USUARIO> por su nombre de usuario de
#  GitHub en la linea de abajo Y en el comando de una linea.
#  No hay ningun usuario inventado aqui: <USUARIO> es un marcador
#  que NO funciona hasta que se reemplaza por el usuario real.
#
#  Lo que hace este script:
#    1) Revisa que se corre como root.
#    2) Instala git, wget, curl y unzip si faltan.
#    3) Baja el panel: con git (clone a /root/licht-panel) o, si
#       git falla, con wget del zip de main, unzip y renombre.
#    4) Corre bash install.sh dentro de la carpeta.
#    5) Si la terminal es interactiva, abre el panel (feerlicht);
#       si no, imprime los siguientes pasos.
#
#  No pide licencia, no llama a ningun servidor de licencias, no
#  trae dominio, IP, usuario, contrasena, llave ni token: el repo
#  es el de Fernando y el panel es suyo.
# ============================================================================
set -u

# --- EL UNICO VALOR A CAMBIAR: tu usuario de GitHub ---------------------------
# Reemplaza <USUARIO> por tu nombre de usuario de GitHub, sin < >.
# Ejemplo: si tu usuario es "tu-usuario", queda GITHUB_USER="tu-usuario".
GITHUB_USER="<USUARIO>"
REPO_NAME="licht-panel"
BRANCH="main"
DEST_DIR="/root/licht-panel"

if [ "$GITHUB_USER" = "<USUARIO>" ] || [ -z "$GITHUB_USER" ]; then
  echo "ERROR: primero reemplaza <USUARIO> por tu usuario de GitHub"
  echo "en este archivo (linea GITHUB_USER) y en el comando de una"
  echo "linea. Ver README.md, seccion 'Instalacion en una linea'."
  exit 1
fi

if [ "$(id -u)" != "0" ]; then
  echo "Corre este instalador como root (en DigitalOcean el usuario es root)."
  exit 1
fi

echo "=============================================================="
echo "  LICHT PANEL v3.2 - Instalador remoto (sin licencia)"
echo "  Repo: https://github.com/$GITHUB_USER/$REPO_NAME"
echo "=============================================================="

echo "--- Instalando herramientas (git, wget, curl, unzip) ---"
apt-get update -y 2>/dev/null || apt update -y 2>/dev/null || true
apt-get install -y git wget curl unzip 2>/dev/null || apt install -y git wget curl unzip 2>/dev/null || true

echo "--- Bajando el panel a $DEST_DIR ---"
rm -rf "$DEST_DIR" /tmp/licht-panel-main.zip /tmp/licht-panel-main 2>/dev/null || true
DESCARGADO=0
if command -v git >/dev/null 2>&1; then
  if git clone "https://github.com/$GITHUB_USER/$REPO_NAME.git" "$DEST_DIR" 2>/dev/null; then
    DESCARGADO=1
    echo "Descargado con git."
  else
    echo "git clone fallo, intentando con wget (zip)..."
  fi
fi
if [ "$DESCARGADO" = "0" ]; then
  if wget -O /tmp/licht-panel-main.zip "https://github.com/$GITHUB_USER/$REPO_NAME/archive/refs/heads/$BRANCH.zip" 2>/dev/null \
     && unzip -q /tmp/licht-panel-main.zip -d /tmp/ 2>/dev/null \
     && [ -d "/tmp/$REPO_NAME-$BRANCH" ]; then
    mv "/tmp/$REPO_NAME-$BRANCH" "$DEST_DIR"
    rm -f /tmp/licht-panel-main.zip
    DESCARGADO=1
    echo "Descargado con wget (zip)."
  fi
fi
if [ "$DESCARGADO" = "0" ] || [ ! -f "$DEST_DIR/panel.sh" ] || [ ! -d "$DEST_DIR/core" ]; then
  echo "ERROR: no se pudo bajar el panel de https://github.com/$GITHUB_USER/$REPO_NAME"
  echo "Revisa que el repo sea PUBLICO, que se llame $REPO_NAME, que tenga"
  echo "panel.sh, install.sh y core/ en la raiz, y que <USUARIO> sea tu usuario."
  exit 1
fi

echo "--- Instalando el panel (bash install.sh) ---"
cd "$DEST_DIR" || exit 1
bash install.sh || { echo "ERROR: install.sh fallo."; exit 1; }

echo ""
echo "[OK] LICHT PANEL v3.2 instalado desde GitHub."
echo ""
echo "Siguientes pasos:"
echo "  1) Abre el panel:  feerlicht"
echo "  2) Pon tu dominio en [6] -> [1] (primero en GRIS Solo DNS,"
echo "     luego en NARANJA Proxied en Cloudflare)."
echo "  3) Instala el motor en [4] -> [1]."
echo "  4) Crea tu primera cuenta en [1] -> [1] -> [1] Normal."
echo "  5) Prueba en HTTP Custom: Payload Host <tu-dominio>,"
echo "     Proxy 104.18.25.189:80, SSH <tu-dominio>:80 (espera 101)."
echo ""
if [ -t 0 ]; then
  echo "Abriendo el panel..."
  exec feerlicht
fi
