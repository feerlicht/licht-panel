#!/usr/bin/env bash
# FEERLICHT v3.6 - core/sshws.sh
# Instalador del servicio ssh-ws (proxy WS interno -> SSH 22).
# Uso: bash core/sshws.sh install   (lo llama activar_ssh_ws() en motor.sh)
# v3.6 (DARNIX en Lupita): si ya existe /usr/bin/ssh-ws en el VPS
# (binario v1.3-Stable de Risqi Nur Fadhilah, copiado de Lupita con
# scp), el servicio usa EL BINARIO:
#   /usr/bin/ssh-ws -b 0.0.0.0 -p 10015 -t 127.0.0.1:22
#     -l /var/log/ssh-ws.log --auth-log /var/log/auth.log --api-port 8081
# Si NO existe el binario, se usa el Python propio:
#   python3 /usr/local/bin/feerlicht-ws-proxy.py
#   con SSHWS_PORTS=10015,10080, Restart=always.
# El panel NUNCA sobrescribe ni descarga /usr/bin/ssh-ws: solo lo
# usa si ya esta en el servidor. El binario NO va en el zip.
# El proxy Python (core/ws_proxy.py) lee SSHWS_PORTS del entorno y
# escucha en cada puerto de la lista. Si se le pasa un puerto como
# argumento (feerlicht-ws-proxy.py 10015), usa solo ese (compatibilidad).

sshws_instalar() {
  if [ "${DRYRUN:-0}" = "1" ]; then
    echo "[DRY-RUN] ssh-ws: binario /usr/bin/ssh-ws si existe, si no Python /usr/local/bin/feerlicht-ws-proxy.py (10015,10080)"
    return 0
  fi
  # --- Camino binario (v3.6, preferido si ya esta en el VPS) ---
  if [ -x /usr/bin/ssh-ws ]; then
    cat > /etc/systemd/system/ssh-ws.service <<SVCEOF
[Unit]
Description=Feerlicht SSH-WS binario (10015) -> SSH 22
After=network.target ssh.service
[Service]
ExecStart=/usr/bin/ssh-ws -b 0.0.0.0 -p 10015 -t 127.0.0.1:22 -l /var/log/ssh-ws.log --auth-log /var/log/auth.log --api-port 8081
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
SVCEOF
    systemctl daemon-reload 2>/dev/null || true
    systemctl enable ssh-ws 2>/dev/null || true
    echo "Servicio ssh-ws creado: binario /usr/bin/ssh-ws (DARNIX v1.3) en 10015."
    return 0
  fi
  # --- Camino Python (respaldo, como v3.2-v3.5) ---
  local proxy="/usr/local/bin/feerlicht-ws-proxy.py"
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
  echo "Servicio ssh-ws creado: Python $proxy (puertos 10015,10080)."
}

sshws_pro_instalar() {
  # v3.6: segunda instancia del mismo binario en el puerto 10080
  # (como ssh-ws-pro en Lupita: -p 2082 alli; aqui 10080, el
  # segundo puerto del Python). Solo si existe /usr/bin/ssh-ws-pro.
  if [ "${DRYRUN:-0}" = "1" ]; then
    echo "[DRY-RUN] ssh-ws-pro: binario /usr/bin/ssh-ws-pro en 10080, api 8082"
    return 0
  fi
  if [ ! -x /usr/bin/ssh-ws-pro ]; then
    echo "Sin /usr/bin/ssh-ws-pro: el puerto 10080 lo cubre el Python (10015,10080) o queda solo 10015."
    return 0
  fi
  cat > /etc/systemd/system/ssh-ws-pro.service <<SVCEOF
[Unit]
Description=Feerlicht SSH-WS binario (10080) -> SSH 22
After=network.target ssh.service
[Service]
ExecStart=/usr/bin/ssh-ws-pro -b 0.0.0.0 -p 10080 -t 127.0.0.1:22 -l /var/log/ssh-ws-pro.log --auth-log /var/log/auth.log --api-port 8082
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
SVCEOF
  systemctl daemon-reload 2>/dev/null || true
  systemctl enable ssh-ws-pro 2>/dev/null || true
  echo "Servicio ssh-ws-pro creado: binario /usr/bin/ssh-ws-pro en 10080."
}

# Solo correr el dispatch si el archivo se ejecuta directo
# (bash core/sshws.sh install), no cuando el panel lo carga con ".".
if [ "${BASH_SOURCE[0]:-}" = "${0:-}" ]; then
  case "${1:-}" in
    install) sshws_instalar ;;
    install-pro) sshws_pro_instalar ;;
    *) echo "Uso: bash core/sshws.sh install [install-pro]" ;;
  esac
fi
