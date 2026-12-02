#!/usr/bin/env bash
# FEERLICHT v3.2 - core/sshws.sh
# Instalador del servicio ssh-ws (proxy WS interno -> SSH 22).
# Uso: bash core/sshws.sh install   (lo llama activar_ssh_ws() en motor.sh)
# Crea /etc/systemd/system/ssh-ws.service:
#   ExecStart python3 /usr/local/bin/feerlicht-ws-proxy.py
#   con SSHWS_PORTS=10015,10080, Restart=always.
# El proxy (core/ws_proxy.py) lee SSHWS_PORTS del entorno y escucha
# en cada puerto de la lista. Si se le pasa un puerto como argumento
# (feerlicht-ws-proxy.py 10015), usa solo ese (compatibilidad).
# No copia codigo de Golbert: el servicio y el proxy son propios.

sshws_instalar() {
  local proxy="/usr/local/bin/feerlicht-ws-proxy.py"
  if [ "${DRYRUN:-0}" = "1" ]; then
    echo "[DRY-RUN] Crear /etc/systemd/system/ssh-ws.service (ExecStart python3 $proxy, SSHWS_PORTS=10015,10080)"
    return 0
  fi
  if [ ! -f "$proxy" ]; then
    if [ -f "${PANEL_DIR:-/etc/feerlicht-panel-v3}/core/ws_proxy.py" ]; then
      cp "${PANEL_DIR:-/etc/feerlicht-panel-v3}/core/ws_proxy.py" "$proxy"
      chmod 755 "$proxy"
    else
      echo "ERROR: no se encontro ws_proxy.py para instalar ssh-ws."
      return 1
    fi
  fi
  cat > /etc/systemd/system/ssh-ws.service <<SVCEOF
[Unit]
Description=Feerlicht SSH-WS (10015,10080) -> SSH 22
After=network.target ssh.service
[Service]
Environment="SSHWS_PORTS=10015,10080"
ExecStart=/usr/bin/python3 $proxy
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
SVCEOF
  systemctl daemon-reload 2>/dev/null || true
  systemctl enable ssh-ws 2>/dev/null || true
  echo "Servicio ssh-ws creado: $proxy (puertos 10015,10080)."
}

# Solo correr el dispatch si el archivo se ejecuta directo
# (bash core/sshws.sh install), no cuando el panel lo carga con ".".
if [ "${BASH_SOURCE[0]:-}" = "${0:-}" ]; then
  case "${1:-}" in
    install) sshws_instalar ;;
    *) echo "Uso: bash core/sshws.sh install" ;;
  esac
fi
