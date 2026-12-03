#!/usr/bin/env bash
# ============================================================================
#  FEERLICHT - PANEL DE CONTROL VPS  v3.6 (MODULAR, simple, solo Termius)
#  Panel propio, escrito desde cero para Ubuntu 24.04 en DigitalOcean
#  (Droplet, usuario root, instalacion limpia). Sin llave de licencia,
#  sin codigo de Golbert (no lo tenemos) y sin copiar DARNIX.
#  La ESTRUCTURA es la de Golbert (un modulo por cada cosa, como en
#  /etc/vps-manager/core/), pero el codigo es propio, heredado del
#  FEERLICHT v2.0 (un solo archivo, 1701 lineas) que ya funciono en
#  Ohio, ahora partido en modulos para que sea facil de arreglar:
#
#    core/common.sh      utilidades, config, cabecera, contadores
#    core/ssh.sh         cuentas SSH (crear, renovar, borrar, bloquear...)
#    core/motor.sh       motor HAProxy + SSH-WS
#    core/xray.sh        Xray opcional (VMess, VLESS, Trojan)
#    core/ssl_domain.sh  dominio y SSL (Cloudflare gris -> naranja)
#    core/system.sh      sistema, puertos, root SSH, ajustes, desinstalar
#    core/menu.sh        menu principal
#    core/sshws.sh       instalador del servicio ssh-ws (10015,10080)
#    core/ws_proxy.py    proxy WS interno 127.0.0.1:10015,10080 -> SSH 22
#
#  Uso (como root en el Droplet):
#    feerlicht                       (despues de instalar con install.sh)
#    bash panel.sh                   (desde la carpeta del panel)
#    bash panel.sh --dry-run         (prueba sin tocar el sistema)
#    bash panel.sh --test            (prueba: abre el menu y sale)
#
#  Datos locales (solo en la VPS, permisos 600):
#    /etc/feerlicht-panel-v3/config     VPS_IP, dominio, proxy Cloudflare
#    /etc/feerlicht-panel-v3/users.db   NORMAL: usuario|expiracion|gb|ip_limite|estado|tipo|creado
#    /etc/feerlicht-panel-v3/users_hwid.db  HWID: mismo formato
#    /etc/feerlicht-panel-v3/users_token.db TOKEN: mismo formato
#    /etc/feerlicht-panel-v3/users_demo.db  DEMO: mismo formato
#    /etc/feerlicht-panel-v3/xray.db    proto|nombre|uuid|expiracion|estado|creado
#    /etc/feerlicht-panel-v3/banner.html  banner HTML del panel
#  Las contrasenas SSH NUNCA se guardan en estos archivos.
#  Los UUID de VLESS/VMess y las claves Trojan SI se guardan en
#  xray.db (son las credenciales de esas cuentas): permiso 600,
#  no se comparten por chat.
#
#  Arquitectura del motor v3.2 (un solo frontend, codigo propio):
#    HAProxy frontend multi_front: 80 + 443 (TLS, cert /etc/haproxy/<dominio>.pem)
#      -> gRPC a grpc_router 127.0.0.1:10020, /vless|/vmess|/trojan|/ss|/xhttp
#         a sus backends Xray (10001/10002/10003/10004/10005), resto a ssh-ws
#         127.0.0.1:10015; SSH-2.0 crudo a sshd 127.0.0.1:2222 (v3.6, DARNIX)
#    HAProxy frontend grpc_front 127.0.0.1:10020 (accept-proxy, proto h2)
#      -> /vmess-grpc 10011, /vless-grpc 10012, /trojan-grpc 10007
#    Puertos 2082/8080: frontends extra opcionales, solo a ssh-ws.
#    ssh-ws: servicio ssh-ws, proxy Python en 127.0.0.1:10015,10080
#    ssh-ws: proxy Python en 127.0.0.1:10015, handshake RFC6455
#            completo + desempaquetado del primer frame WebSocket;
#            v3.5: despues del 101 el relevo es CRUDO (sin frames
#            0x82), estilo Golbert, para SSL/TLS Proxy + Payload.
#            v3.6: SSH-2.0 crudo va directo a sshd:2222 (ruta DARNIX),
#            y ssh-ws usa el binario /usr/bin/ssh-ws si ya esta en el VPS.
#    Xray: un proceso por protocolo (como DARNIX), configs en
#          /etc/xray/<proto>/config.json, puertos 10001 VMess,
#          10002 VLESS, 10003 Trojan WS, 10007 Trojan gRPC.
#    Xray 26.11.9 NO detecta el formato de un archivo .new y su
#    prueba de config falla sin "-format json": este panel SIEMPRE
#    prueba con "xray run -test -format json -c" y, si Xray falla,
#    avisa y SIGUE: SSH y HAProxy quedan ON aunque Xray quede OFF.
#    Nunca se bloquea el motor por un fallo de Xray.
# ============================================================================
set -u
VERSION="FEERLICHT v3.6"
PANEL_NOMBRE="LICHT PANEL — FEERLICHT VPS PREMIUM v3.6"

# --- Modo prueba ------------------------------------------------------------
DRYRUN=0
TESTMODE=0
case "${1:-}" in
  --dry-run) DRYRUN=1 ;;
  --test) DRYRUN=1; TESTMODE=1 ;;
esac

# --- Donde vive el panel -----------------------------------------------------
# Instalado: /etc/feerlicht-panel-v3/ (panel.sh + core/).
# Sin instalar (prueba desde la carpeta): la carpeta de este script.
if [ -d "/etc/feerlicht-panel-v3/core" ]; then
  PANEL_DIR="/etc/feerlicht-panel-v3"
  CORE_DIR="/etc/feerlicht-panel-v3/core"
else
  PANEL_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
  CORE_DIR="$PANEL_DIR/core"
fi

if [ "$DRYRUN" = "1" ]; then
  DATA_DIR="/tmp/feerlicht-panel-v3-test"
  echo "[MODO PRUEBA] No se toca el sistema. Datos en $DATA_DIR"
else
  DATA_DIR="/etc/feerlicht-panel-v3"
fi

CONFIG_FILE="$DATA_DIR/config"
USERS_FILE="$DATA_DIR/users.db"
USERS_HWID_FILE="$DATA_DIR/users_hwid.db"
USERS_TOKEN_FILE="$DATA_DIR/users_token.db"
USERS_DEMO_FILE="$DATA_DIR/users_demo.db"
XRAY_FILE="$DATA_DIR/xray.db"
BANNER_HTML="$DATA_DIR/banner.html"
BANNER_TXT="/etc/ssh/banner-feerlicht.txt"
WS_SOURCE="$PANEL_DIR/core/ws_proxy.py"
WS_SCRIPT="/usr/local/bin/feerlicht-ws-proxy.py"
WS_SERVICE="/etc/systemd/system/ssh-ws.service"
HAPROXY_CFG="/etc/haproxy/haproxy.cfg"
HAPROXY_CONFIG="/etc/haproxy/haproxy.cfg"
CERT_DIR="/etc/haproxy"
HAPROXY_PEM="/etc/haproxy/feerlicht.pem"
PANEL_CERT_DIR="$DATA_DIR/cert"
WS_EXTRA_PORTS="2082 8080"
SSHWS_PORTS="10015,10080"
XRAY_DIR="/etc/xray"

# Valores por defecto (se detectan / se piden en el primer uso).
# NUNCA pongas aqui una IP, dominio, usuario o contrasena real de
# Fernando: todo se detecta o se pide en pantalla.
VPS_IP=""
DOMAIN=""
CLOUDFLARE_PROXY="104.18.25.189"
WS_PORTS="80 2082 8080"

# --- Cargar modulos ----------------------------------------------------------
for _mod in common ssh sshws motor xray ssl_domain system menu; do
  _f="$PANEL_DIR/core/$_mod.sh"
  if [ -f "$_f" ]; then
    # shellcheck disable=SC1090
    . "$_f"
  else
    echo "ERROR: falta el modulo $_f. Reinstala el panel con install.sh."
    exit 1
  fi
done

# --- Inicio ------------------------------------------------------------------
main() {
  if [ "$DRYRUN" = "0" ] && [ "$(id -u)" != "0" ]; then
    echo "Este panel se corre como root. En DigitalOcean entra con"
    echo "usuario root en Termius y corre: feerlicht"
    exit 1
  fi
  cargar_config
  if [ -z "$DOMAIN" ] && [ "$TESTMODE" = "0" ]; then
    linea_neon "$NEON_MAGENTA"
    banner_licht
    printf '%s  PRIMER USO - FEERLICHT v3.6%s\n' "$NEON_BOLD" "$NEON_RESET"
    linea_neon "$NEON_CYAN"
    echo "  IP detectada: ${VPS_IP:-no detectada}"
    echo "  Escribe tu dominio (ej. digital.tudominio.com) o pulsa"
    echo "  ENTER para dejarlo vacio por ahora (se configura luego"
    echo "  en [6] Dominio). Sin dominio, las cuentas usan la IP."
    read -r -p "Dominio: " DOMAIN
    if [ -n "$DOMAIN" ] && ! dominio_valido "$DOMAIN"; then
      echo "Dominio no valido, se deja vacio."
      DOMAIN=""
    fi
    guardar_config
  fi
  menu_principal
}

main
