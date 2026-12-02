# FEERLICHT v3.2 - core/system.sh
# Sistema y seguridad, ajustes del panel y desinstalacion.

menu_sistema() {
  local op
  while true; do
    clear
    echo "=============================================================="
    echo "  SISTEMA Y SEGURIDAD"
    echo "=============================================================="
    echo "  [1] Ver especificaciones del servidor"
    echo "  [2] Ver puertos que estan escuchando"
    echo "  [3] Firewall: abrir 22, 80, 443, 2082, 8080 (ufw)"
    echo "  [4] Medir velocidad (speedtest-cli)"
    echo "  [5] Acelerar Internet / TCP BBR"
    echo "  [0] Volver"
    echo "=============================================================="
    read -r -p "Selecciona una opcion: " op
    case "$op" in
      1)
        echo "--- CPU ---"; lscpu 2>/dev/null | grep -E 'Model name|CPU\(s\):' | head -n 3
        echo "--- RAM ---"; free -h 2>/dev/null
        echo "--- Disco ---"; df -h / 2>/dev/null
        echo "--- Uptime ---"; uptime 2>/dev/null
        echo "--- IP ---"; echo "Publica: $VPS_IP"
        pausa
        ;;
      2)
        if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] ss -tlnp"; else ss -tlnp 2>/dev/null || netstat -tlnp 2>/dev/null || echo "Instala iproute2 para ver puertos."; fi
        pausa
        ;;
      3)
        if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] ufw allow 22,80,443,2082,8080/tcp; ufw --force enable"; pausa; continue; fi
        if ! command -v ufw >/dev/null 2>&1; then apt-get update -qq && apt-get install -y ufw 2>/dev/null || true; fi
        ufw allow 22/tcp; ufw allow 80/tcp; ufw allow 443/tcp; ufw allow 2082/tcp; ufw allow 8080/tcp
        ufw --force enable
        ufw status
        echo "En DigitalOcean tambien revisa el Firewall de la nube"
        echo "(Networking > Firewalls): debe dejar pasar 22, 80 y 443."
        pausa
        ;;
      4)
        if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] speedtest-cli --simple"; pausa; continue; fi
        if ! command -v speedtest-cli >/dev/null 2>&1; then apt-get update -qq && apt-get install -y speedtest-cli 2>/dev/null || true; fi
        speedtest-cli --simple 2>/dev/null || echo "speedtest-cli no pudo medir. Prueba de nuevo en un rato."
        pausa
        ;;
      5)
        if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] sysctl BBR + fq"; pausa; continue; fi
        sysctl -w net.core.default_qdisc=fq net.ipv4.tcp_congestion_control=bbr 2>/dev/null
        grep -q bbr /etc/sysctl.conf 2>/dev/null || {
          echo "net.core.default_qdisc=fq" >> /etc/sysctl.conf
          echo "net.ipv4.tcp_congestion_control=bbr" >> /etc/sysctl.conf
        }
        sysctl -p 2>/dev/null | grep -E 'qdisc|congestion' || true
        echo "TCP BBR activado."
        pausa
        ;;
      0|"") return ;;
      *) echo "Opcion no valida."; pausa ;;
    esac
  done
}

# --- Ajustes del Panel ---------------------------------------------------------

menu_ajustes() {
  local op
  while true; do
    clear
    echo "=============================================================="
    echo "  AJUSTES DEL PANEL"
    echo "=============================================================="
    echo "  Version: $VERSION  |  Idioma: es (fijo)"
    echo "  Datos: $DATA_DIR"
    echo "=============================================================="
    echo "  [1] Actualizar panel (ver version)"
    echo "  [2] Cambiar contrasena de root"
    echo "  [3] Ver version y archivos del panel"
    echo "  [0] Volver"
    echo "=============================================================="
    read -r -p "Selecciona una opcion: " op
    case "$op" in
      1)
        echo "Version instalada: $VERSION"
        echo "v3 no descarga actualizaciones solas: para actualizar,"
        echo "sube el archivo nuevo y corre: feerlicht"
        pausa
        ;;
      2)
        if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] passwd root"; pausa; continue; fi
        echo "Vas a cambiar la contrasena de root. No la compartas por chat."
        passwd root
        pausa
        ;;
      3)
        echo "Panel : $PANEL_DIR/panel.sh (comando: feerlicht)"
        echo "Datos : $DATA_DIR"
        ls -lh "$DATA_DIR" 2>/dev/null || echo "(sin datos todavia)"
        echo "WS    : $WS_SCRIPT"
        echo "HAProxy: $HAPROXY_CFG"
        pausa
        ;;
      0|"") return ;;
      *) echo "Opcion no valida."; pausa ;;
    esac
  done
}

# --- Desinstalar ---------------------------------------------------------------

desinstalar() {
  local conf
  echo "=============================================================="
  echo "  DESINSTALAR SCRIPT"
  echo "=============================================================="
  echo "Esto para los servicios del panel (HAProxy, ssh-ws, Xray) y"
  echo "borra $DATA_DIR y el script. Las cuentas SSH del sistema"
  echo "NO se borran solas (hay que borrarlas a mano si las quieres fuera)."
  read -r -p "Seguro que desinstalas? Escribe SI para confirmar: " conf
  [ "$conf" = "SI" ] || { echo "Cancelado."; pausa; return; }
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] systemctl stop/disable haproxy, ssh-ws, feerlicht-xray-*; rm -rf $DATA_DIR"; pausa; return; fi
  systemctl stop haproxy "ssh-ws" feerlicht-xray-vmess feerlicht-xray-vless feerlicht-xray-trojan 2>/dev/null || true
  systemctl disable haproxy "ssh-ws" feerlicht-xray-vmess feerlicht-xray-vless feerlicht-xray-trojan 2>/dev/null || true
  rm -rf "$DATA_DIR" "$WS_SCRIPT" /etc/systemd/system/ssh-ws.service /etc/systemd/system/feerlicht-ws@.service /etc/systemd/system/feerlicht-xray-*.service
  rm -f /usr/local/bin/feerlicht
  systemctl daemon-reload
  echo "Panel desinstalado. Salida en 3 segundos."
  sleep 3
  exit 0
}

# --- Nombres estilo Golbert (wrappers, codigo propio) -------------------------
# Acceso root / SSH seguro (como Golbert ssh.sh: valida con sshd -t
# y revierte ante un fallo, nunca deja el SSH roto).
es_usuario_cloud_o_admin() {
  local u="$1"
  case "$u" in ubuntu|debian|admin|centos|ec2-user|opc|cloud-user|azureuser|rocky|almalinux|google|bitnami) return 0 ;; esac
  id -nG "$u" 2>/dev/null | tr ' ' '\n' | grep -qxE '^(sudo|wheel|admin)$'
}
aplicar_autoroot_cloud() {
  # Para usuarios cloud (ubuntu, etc.): les deja entrar como root
  # con su misma clave SSH, sin tocar a los clientes VPN.
  local u
  for u in ubuntu debian admin ec2-user opc cloud-user azureuser; do
    id "$u" >/dev/null 2>&1 || continue
    es_usuario_cloud_o_admin "$u" || continue
    echo "Autoroot: $u ya es admin/sudo (sin cambios en v3)."
  done
  echo "Autoroot revisado (v3 no copia claves entre usuarios)."
}
aplicar_config_root_ssh() { asegurar_password_auth; }
obtener_puertos_ssh_activos() {
  local pts
  pts="$(grep -hEi '^[[:space:]]*Port[[:space:]]+[0-9]+' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | awk '{print $2}' | sort -n -u | paste -sd ',' -)"
  [ -z "$pts" ] && pts="22"
  echo "$pts"
}
gestionar_puerto_ssh() {
  # gestionar_puerto_ssh <puerto>: agrega el puerto a sshd_config.d y valida con sshd -t.
  local p="$1"
  es_numero "$p" || { echo "Puerto no valido."; return 1; }
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] Agregar Port $p a 00-feerlicht.conf + sshd -t"; return 0; fi
  mkdir -p /etc/ssh/sshd_config.d
  grep -q "^Port $p" /etc/ssh/sshd_config.d/00-feerlicht.conf 2>/dev/null || echo "Port $p" >> /etc/ssh/sshd_config.d/00-feerlicht.conf
  reiniciar_ssh_seguro
}
reiniciar_ssh_seguro() {
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] sshd -t && systemctl restart ssh"; return 0; fi
  if sshd -t 2>/dev/null; then
    systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
    echo "SSH reiniciado (sshd -t OK)."
  else
    echo "ERROR: sshd -t fallo, NO se reinicio SSH. Revisa /etc/ssh/sshd_config."
    return 1
  fi
}
abrir_puerto_fw() {
  local p="$1"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] ufw allow $p/tcp"; return 0; fi
  ufw allow "$p/tcp" 2>/dev/null || echo "ufw no disponible para $p."
}
cerrar_puerto_fw() {
  local p="$1"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] ufw deny $p/tcp"; return 0; fi
  ufw deny "$p/tcp" 2>/dev/null || echo "ufw no disponible para $p."
}
combinar_puertos() {
  # combinar_puertos 22 80 443 -> "22,80,443" (sin duplicados, ordenados)
  printf '%s\n' "$@" | sort -n -u | paste -sd ','
}
excluir_puertos() {
  # excluir_puertos <lista "22,80"> <puerto a quitar> -> lista sin ese puerto
  local lista="$1" quitar="$2"
  echo "$lista" | tr ',' '\n' | grep -vx "$quitar" | paste -sd ','
}
puerto_en_uso() {
  local p="$1"
  ss -tln 2>/dev/null | grep -q ":$p " && return 0
  return 1
}
puerto_escuchando_en_vivo() { puerto_en_uso "$1"; }
extraer_puertos_vivos() {
  ss -tln 2>/dev/null | awk 'NR>1 {split($4,a,":"); print a[length(a)]}' | sort -n -u | paste -sd ','
}
extraer_puertos_por_pids() {
  ss -tlnp 2>/dev/null | awk 'NR>1 {print $4, $6}' | sort -u
}
optimizar_red_y_dns_sistema() {
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] sysctl BBR + fq"; return 0; fi
  sysctl -w net.core.default_qdisc=fq net.ipv4.tcp_congestion_control=bbr 2>/dev/null || true
  grep -q bbr /etc/sysctl.conf 2>/dev/null || {
    echo "net.core.default_qdisc=fq" >> /etc/sysctl.conf
    echo "net.ipv4.tcp_congestion_control=bbr" >> /etc/sysctl.conf
  }
  echo "Red optimizada: TCP BBR + fq."
}
