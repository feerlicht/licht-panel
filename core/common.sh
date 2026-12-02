# LICHT PANEL v3.2 - core/common.sh
# Utilidades, config, cabecera y contadores. Sin licencias ni tokens.

pausa() {
  [ "$TESTMODE" = "1" ] && return 0
  echo ""
  read -r -p "Pulsa ENTER para seguir... " _x || true
}

es_numero() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

usuario_valido() {
  case "$1" in
    ''|*[!a-zA-Z0-9_-]*) return 1 ;;
    *) [ "${#1}" -le 32 ] ;;
  esac
}

dominio_valido() {
  case "$1" in
    *'://'*) return 1 ;;
    *_*) return 1 ;;
    *' '*) return 1 ;;
  esac
  echo "$1" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*\.[A-Za-z]{2,}$'
}

fecha_mas_dias() {
  local dias="$1"
  if [ "$dias" = "0" ]; then echo "nunca"; else date -d "+$dias days" +%Y-%m-%d; fi
}

fecha_mas_minutos() {
  date -d "+$1 minutes" "+%Y-%m-%d %H:%M"
}

dias_restantes() {
  # dias_restantes <YYYY-MM-DD | YYYY-MM-DD HH:MM | nunca>
  local exp="$1" hoy seg_exp seg_hoy diff
  if [ "$exp" = "nunca" ] || [ -z "$exp" ]; then echo "sin venc."; return; fi
  hoy="$(date +%Y-%m-%d\ %H:%M)"
  seg_exp="$(date -d "$exp" +%s 2>/dev/null || echo 0)"
  seg_hoy="$(date -d "$hoy" +%s 2>/dev/null || echo 0)"
  diff=$(( (seg_exp - seg_hoy) / 60 ))
  if [ "$diff" -le 0 ]; then echo "0 (vencida)";
  elif [ "$diff" -lt 1440 ]; then echo "$(( diff / 60 ))h $(( diff % 60 ))m";
  else echo $(( diff / 1440 )); fi
}

expirado() {
  # expirado <expiracion> -> 0 si ya vencio, 1 si no.
  local exp="$1" seg_exp seg_hoy
  [ "$exp" = "nunca" ] && return 1
  [ -z "$exp" ] && return 1
  seg_exp="$(date -d "$exp" +%s 2>/dev/null || echo 0)"
  seg_hoy="$(date +%s)"
  [ "$seg_exp" -le "$seg_hoy" ]
}

gb_texto() { if [ "$1" = "0" ]; then echo "Ilimitado"; else echo "$1 GB"; fi; }

ip_texto() { if [ "$1" = "0" ]; then echo "Ilimitado"; else echo "$1"; fi; }

detectar_ip() {
  local ip=""
  ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  if [ -z "$ip" ] && command -v curl >/dev/null 2>&1; then
    ip="$(curl -s -m 5 ifconfig.me 2>/dev/null || true)"
  fi
  echo "$ip"
}

usuarios_db_archivos() {
  # Lista, una por linea, todos los archivos de usuarios SSH.
  printf '%s\n' "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE"
}

users_db_for_tipo() {
  # users_db_for_tipo <normal|hwid|token|demo> -> archivo de ese tipo.
  case "${1:-normal}" in
    hwid) echo "$USERS_HWID_FILE" ;;
    token) echo "$USERS_TOKEN_FILE" ;;
    demo) echo "$USERS_DEMO_FILE" ;;
    *) echo "$USERS_FILE" ;;
  esac
}

users_db_todos() {
  # Imprime todas las filas de usuarios, de los 4 archivos, sin duplicar
  # la cabecera (no hay cabecera: son filas usuario|...|tipo|creado).
  local f
  for f in "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE"; do
    [ -f "$f" ] && cat "$f" 2>/dev/null
  done
}

migrar_db_usuarios() {
  # v3.1: las cuentas ya no viven en un solo users.db. Si un users.db
  # de v3.1 (o anterior) trae filas con tipo hwid/token/demo, se mueven
  # a su archivo, sin borrar las que ya esten ahi. Idempotente: si una
  # fila ya existe en el destino, no se duplica. Solo corre si hay algo
  # que mover, y deja en users.db solo las NORMAL (y las sin tipo).
  local f linea u tipo destino
  [ -s "$USERS_FILE" ] || return 0
  # ¿Hay alguna fila que no sea normal? Si no, no hay nada que migrar.
  if ! awk -F'|' '$6=="hwid" || $6=="token" || $6=="demo" {found=1; exit} END{exit !found}' "$USERS_FILE" 2>/dev/null; then
    return 0
  fi
  while IFS='|' read -r u _e _g _i _s tipo _c; do
    [ -n "$u" ] || continue
    case "$tipo" in
      hwid|token|demo) ;;
      *) continue ;;
    esac
    destino="$(users_db_for_tipo "$tipo")"
    touch "$destino" 2>/dev/null || true
    if ! grep -q "^${u}|" "$destino" 2>/dev/null; then
      grep "^${u}|" "$USERS_FILE" 2>/dev/null >> "$destino"
    fi
  done < "$USERS_FILE"
  # Quitar del users.db las filas ya migradas (quedan solo normal/sin tipo).
  awk -F'|' '$6=="normal" || $6=="" {print}' "$USERS_FILE" > "$USERS_FILE.tmp" 2>/dev/null \
    && mv "$USERS_FILE.tmp" "$USERS_FILE"
  for f in "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE"; do
    chmod 600 "$f" 2>/dev/null || true
  done
}

cargar_config() {
  mkdir -p "$DATA_DIR" 2>/dev/null || true
  if [ -f "$CONFIG_FILE" ]; then
    while IFS='=' read -r k v; do
      case "$k" in
        VPS_IP) VPS_IP="$v" ;;
        DOMAIN) DOMAIN="$v" ;;
        CLOUDFLARE_PROXY) CLOUDFLARE_PROXY="$v" ;;
        WS_PORTS) WS_PORTS="$v" ;;
      esac
    done < "$CONFIG_FILE"
  fi
  [ -z "$VPS_IP" ] && VPS_IP="$(detectar_ip)"
  touch "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE" "$XRAY_FILE" 2>/dev/null || true
  chmod 600 "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE" "$XRAY_FILE" 2>/dev/null || true
  migrar_db_usuarios
  guardar_config
}

guardar_config() {
  {
    echo "VPS_IP=$VPS_IP"
    echo "DOMAIN=$DOMAIN"
    echo "CLOUDFLARE_PROXY=$CLOUDFLARE_PROXY"
    echo "WS_PORTS=$WS_PORTS"
  } > "$CONFIG_FILE"
  chmod 600 "$CONFIG_FILE" 2>/dev/null || true
}

servicio_estado() {
  # servicio_estado <nombre> -> [ON] / [OFF] / [--] en prueba
  if [ "$DRYRUN" = "1" ]; then echo "[--]"; return; fi
  if systemctl is-active --quiet "$1" 2>/dev/null; then echo "[ON]"; else echo "[OFF]"; fi
}

contar_lineas() {
  if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi
}

contar_ssh() {
  # contar_ssh <campo> : total | activos | vencidos | bloqueados
  # Lee los 4 archivos de usuarios (normal/hwid/token/demo).
  local total=0 activos=0 vencidos=0 bloqueados=0
  while IFS='|' read -r _u e _g _i s _t _c; do
    [ -n "$_u" ] || continue
    total=$((total + 1))
    if [ "$s" = "bloqueado" ]; then bloqueados=$((bloqueados + 1));
    elif expirado "$e"; then vencidos=$((vencidos + 1));
    else activos=$((activos + 1)); fi
  done <<EOF
$(users_db_todos)
EOF
  case "$1" in
    total) echo "$total" ;;
    activos) echo "$activos" ;;
    vencidos) echo "$vencidos" ;;
    bloqueados) echo "$bloqueados" ;;
  esac
}

contar_xray() {
  # contar_xray <proto> : vmess | vless | trojan
  if [ -f "$XRAY_FILE" ]; then grep -c "^$1|" "$XRAY_FILE" 2>/dev/null | tr -d ' '; else echo 0; fi
}

usuarios_en_linea() {
  if [ "$DRYRUN" = "1" ]; then echo "0"; return; fi
  who 2>/dev/null | awk '{print $1}' | sort -u | wc -l | tr -d ' '
}

# --- Cabecera principal (estilo Golbert) ------------------------------------

cabecera() {
  clear
  local os cpu_ram ip_pub
  os="$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d'"' -f2)"
  [ -z "$os" ] && os="Ubuntu 24.04 LTS"
  cpu_ram="$(free -m 2>/dev/null | awk 'NR==2 {print $3"M/"$2"M"}')"
  [ -z "$cpu_ram" ] && cpu_ram="-"
  ip_pub="${VPS_IP:-sin detectar}"
  echo "=============================================================="
  echo "  $PANEL_NOMBRE"
  echo "=============================================================="
  echo "  OS      : $os"
  echo "  IP      : $ip_pub"
  echo "  Dominio : ${DOMAIN:-sin configurar (opcion 6, luego 1)}"
  echo "  CPU/RAM : carga $(uptime 2>/dev/null | awk -F'load average:' '{print $2}' | cut -d, -f1) / RAM $cpu_ram"
  echo "  Usuarios: $(contar_ssh total) Creados / $(usuarios_en_linea) En Linea"
  echo "  Cuentas : SSH: $(contar_ssh total)  VMESS: $(contar_xray vmess)  VLESS: $(contar_xray vless)  TROJAN: $(contar_xray trojan)"
  echo "--------------------------------------------------------------"
  echo "  SSH $(servicio_estado ssh)  HAPROXY $(servicio_estado haproxy)  XRAY $(servicio_estado feerlicht-xray-vmess)  NGINX $(servicio_estado nginx)"
  echo "  SSH-WS $(servicio_estado "ssh-ws")  SSL/TLS $(servicio_estado haproxy)"
  echo "  HCR [OFF]  E-PROXY [OFF]  SLOWDNS [OFF]  HYSTERIA [OFF]"
  echo "  WIREGUARD [OFF]  ZIVPN [OFF]  BADVPN [OFF]"
  echo "=============================================================="
  echo ""
}

# --- SSH: bases de datos ------------------------------------------------------
# v3.1: una base por tipo (como Golbert), todas con el mismo formato:
#   users.db        NORMAL: usuario|expiracion|gb|ip_limite|estado|tipo|creado
#   users_hwid.db   HWID:   mismo formato
#   users_token.db  TOKEN:  mismo formato
#   users_demo.db   DEMO:   mismo formato (expiracion con fecha y hora)
# estado: activo | bloqueado. tipo: normal | hwid | token | demo
# La contrasena NUNCA se guarda aqui.
# migrar_db_usuarios() mueve las filas hwid/token/demo de un users.db
# viejo (v3.1 o anterior, todo en uno) a su archivo. Ver cargar_config.

# --- Nombres estilo Golbert (wrappers, codigo propio) -------------------------
format_bytes() {
  # format_bytes <bytes> -> "1.5 GB" / "850 MB" / "120 KB"
  local b="${1:-0}" v u
  if [ "$b" -ge 1073741824 ]; then v=$(awk "BEGIN{printf \"%.1f\", $b/1073741824}"); u="GB";
  elif [ "$b" -ge 1048576 ]; then v=$(awk "BEGIN{printf \"%.1f\", $b/1048576}"); u="MB";
  elif [ "$b" -ge 1024 ]; then v=$(awk "BEGIN{printf \"%.1f\", $b/1024}"); u="KB";
  else v="$b"; u="B"; fi
  echo "$v $u"
}
obtener_ip_publica() { detectar_ip; }
leer_conf_valor() {
  # leer_conf_valor <CLAVE> <archivo> -> valor, o vacio.
  grep -E "^${1}=" "${2:-$CONFIG_FILE}" 2>/dev/null | head -n 1 | cut -d'=' -f2-
}
sincronizar_db() {
  mkdir -p "$DATA_DIR" 2>/dev/null || true
  touch "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE" "$XRAY_FILE" 2>/dev/null || true
  chmod 600 "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE" "$XRAY_FILE" 2>/dev/null || true
  migrar_db_usuarios
}
db_actualizar_campo() {
  # db_actualizar_campo <usuario> <campo 1-7> <nuevo valor>
  # Actualiza la fila en el archivo que la contenga (normal/hwid/token/demo).
  # Comparacion exacta con awk -F'|' ($1==u), sin regex, para no confundir
  # usuarios con puntos u otros caracteres.
  local u="$1" campo="$2" val="$3" f tmp
  for f in "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE"; do
    [ -f "$f" ] || continue
    tmp="$f.tmp"
    awk -F'|' -v u="$u" -v c="$campo" -v v="$val" 'BEGIN{OFS="|"} $1==u{$c=v} {print}' "$f" > "$tmp" 2>/dev/null && mv "$tmp" "$f"
    chmod 600 "$f" 2>/dev/null || true
  done
}
db_eliminar_usuario() { ssh_borrar_registro "$1"; }
