# LICHT PANEL v3.4 - core/common.sh
# Utilidades, config, cabecera y contadores. Sin licencias ni tokens.


# --- Colores neon (estilo Golbert, codigo propio) ---------------------------
# Solo decoracion: no cambia ningun texto, numero de menu ni funcion.
# Si la salida no es una terminal (tuberia/archivo) o NO_COLOR esta
# puesto, los colores quedan vacios y el texto sale plano y legible.
# FORCE_COLOR=1 los fuerza tambien sin terminal (para pruebas).
if [ -z "${NO_COLOR:-}" ] && [ "${TERM:-}" != "dumb" ] && { [ -t 1 ] || [ -n "${FORCE_COLOR:-}" ]; }; then
  NEON_RESET=$'\033[0m'
  NEON_BOLD=$'\033[1m'
  NEON_DIM=$'\033[2m'
  NEON_CYAN=$'\033[1;36m'
  NEON_MAGENTA=$'\033[1;35m'
  NEON_YELLOW=$'\033[1;33m'
  NEON_GREEN=$'\033[1;32m'
  NEON_RED=$'\033[1;31m'
  NEON_BLUE=$'\033[1;34m'
  NEON_WHITE=$'\033[1;37m'
else
  NEON_RESET=''; NEON_BOLD=''; NEON_DIM=''
  NEON_CYAN=''; NEON_MAGENTA=''; NEON_YELLOW=''; NEON_GREEN=''
  NEON_RED=''; NEON_BLUE=''; NEON_WHITE=''
fi

linea_neon() {
  # linea_neon <color> : separador de 62 '=' en ese color (por defecto magenta).
  local c="${1:-$NEON_MAGENTA}"
  printf '%s%s%s\n' "$c" "==============================================================" "$NEON_RESET"
}

estado_neon() {
  # estado_neon <[ON]|[OFF]|[--]> : mismo texto, [ON] verde, [OFF] rojo, resto gris.
  case "$1" in
    '[ON]') printf '%s%s%s' "$NEON_GREEN" "$1" "$NEON_RESET" ;;
    '[OFF]') printf '%s%s%s' "$NEON_RED" "$1" "$NEON_RESET" ;;
    *) printf '%s%s%s' "$NEON_DIM" "$1" "$NEON_RESET" ;;
  esac
}

titulo_submenu() {
  # titulo_submenu "TITULO": caja amarilla/naranja estilo DARNIX
  # (solo ASCII, seguro en Termius). Solo vista: sin color el texto
  # es la misma caja con el mismo titulo centrado a la izquierda.
  printf '%s+------------------------------------------------------------+%s\n' "$NEON_YELLOW$NEON_BOLD" "$NEON_RESET"
  printf '%s|  %-56s  |%s\n' "$NEON_YELLOW$NEON_BOLD" "$1" "$NEON_RESET"
  printf '%s+------------------------------------------------------------+%s\n' "$NEON_YELLOW$NEON_BOLD" "$NEON_RESET"
}

linea_fina_neon() {
  # linea_fina_neon: separador de 62 '-' en gris (mismo texto sin color).
  printf '%s%s%s\n' "$NEON_DIM" "--------------------------------------------------------------" "$NEON_RESET"
}

opcion_neon() {
  # opcion_neon <numero> <etiqueta...>: "  [n] > etiqueta" en color
  # neon alterno; [0] y [88] en rojo/negrita. El numero y la etiqueta
  # son los mismos de siempre, solo se agrega el ">" estilo DARNIX.
  local n="$1"; shift
  local c="$NEON_CYAN"
  case "$n" in
    0|88) c="$NEON_RED$NEON_BOLD" ;;
    2|4|6|8|10) c="$NEON_MAGENTA" ;;
    3|7|11) c="$NEON_YELLOW" ;;
    5|9) c="$NEON_GREEN" ;;
    *) c="$NEON_CYAN" ;;
  esac
  printf '%s  [%s] > %s%s\n' "$c" "$n" "$*" "$NEON_RESET"
}

pie_submenu() {
  # pie_submenu: barra roja estilo DARNIX bajo las opciones.
  # "ENTER REGRESA AL MENU ANTERIOR" adaptado a nuestro [0]/ENTER.
  linea_neon "$NEON_RED"
  printf '%s  PULSA ENTER PARA VOLVER AL MENU ANTERIOR%s\n' "$NEON_RED$NEON_BOLD" "$NEON_RESET"
  linea_neon "$NEON_RED"
}

barra_uso() {
  # barra_uso <usado> <total> <texto>: "[|||||.....] texto (38%)"
  # Solo vista, para RAM/DISCO/CPU en la cabecera principal.
  local usado="${1:-0}" total="${2:-1}" texto="${3:-}" pct llenos i barra
  [ "$total" -gt 0 ] 2>/dev/null || total=1
  pct=$(( usado * 100 / total ))
  [ "$pct" -gt 100 ] && pct=100
  llenos=$(( pct * 20 / 100 ))
  barra=""
  i=0; while [ "$i" -lt 20 ]; do if [ "$i" -lt "$llenos" ]; then barra="${barra}|"; else barra="${barra}."; fi; i=$((i + 1)); done
  printf '[%s] %s (%s%%)' "$barra" "$texto" "$pct"
}

banner_licht() {
  # Banner ASCII propio, solo con caracteres ASCII (seguro en Termius).
  printf '%s%s%s\n' "$NEON_CYAN" "  _     ___ ____ _   _ _____" "$NEON_RESET"
  printf '%s%s%s\n' "$NEON_CYAN" " | |   |_ _/ ___| | | |_   _|" "$NEON_RESET"
  printf '%s%s%s\n' "$NEON_MAGENTA" " | |    | | |   | |_| | | |" "$NEON_RESET"
  printf '%s%s%s\n' "$NEON_MAGENTA" " | |___ | | |___|  _  | | |" "$NEON_RESET"
  printf '%s%s%s\n' "$NEON_YELLOW" " |_____|___\____|_| |_| |_|" "$NEON_RESET"
}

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

# --- Cabecera principal (estilo Golbert, neon v3.4) ---------------------------

cabecera() {
  clear
  local os cpu_ram ip_pub
  os="$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d'"' -f2)"
  [ -z "$os" ] && os="Ubuntu 24.04 LTS"
  cpu_ram="$(free -m 2>/dev/null | awk 'NR==2 {print $3"M/"$2"M"}')"
  [ -z "$cpu_ram" ] && cpu_ram="-"
  ip_pub="${VPS_IP:-sin detectar}"
  linea_neon "$NEON_MAGENTA"
  banner_licht
  printf '%s  %s%s\n' "$NEON_BOLD" "$PANEL_NOMBRE" "$NEON_RESET"
  linea_neon "$NEON_CYAN"
  printf '%s  OS      : %s%s%s\n' "$NEON_CYAN" "$NEON_WHITE" "$os" "$NEON_RESET"
  printf '%s  IP      : %s%s%s\n' "$NEON_CYAN" "$NEON_YELLOW" "$ip_pub" "$NEON_RESET"
  printf '%s  Dominio : %s%s%s\n' "$NEON_CYAN" "$NEON_WHITE" "${DOMAIN:-sin configurar (opcion 6, luego 1)}" "$NEON_RESET"
  printf '%s  CPU/RAM : %s%s%s\n' "$NEON_CYAN" "$NEON_WHITE" "carga $(uptime 2>/dev/null | awk -F'load average:' '{print $2}' | cut -d, -f1) / RAM $cpu_ram" "$NEON_RESET"
  printf '%s  Usuarios: %s%s Creados / %s En Linea%s\n' "$NEON_CYAN" "$NEON_WHITE" "$(contar_ssh total)" "$(usuarios_en_linea)" "$NEON_RESET"
  printf '%s  Cuentas : %sSSH: %s  VMESS: %s  VLESS: %s  TROJAN: %s%s\n' "$NEON_CYAN" "$NEON_WHITE" "$(contar_ssh total)" "$(contar_xray vmess)" "$(contar_xray vless)" "$(contar_xray trojan)" "$NEON_RESET"
  _ram_u="$(free -m 2>/dev/null | awk 'NR==2 {print $3}')"; _ram_t="$(free -m 2>/dev/null | awk 'NR==2 {print $2}')"
  _dis_u="$(df -m / 2>/dev/null | awk 'NR==2 {print $3}')"; _dis_t="$(df -m / 2>/dev/null | awk 'NR==2 {print $2}')"
  _cpu_carga="$(uptime 2>/dev/null | awk -F'load average:' '{print $2}' | cut -d, -f1 | tr -d ' ')"
  _cpu_n="$(nproc 2>/dev/null || echo 1)"
  if [ -n "$_ram_u" ] && [ -n "$_ram_t" ]; then
    printf '%s  RAM     : %s%s\n' "$NEON_CYAN" "$(barra_uso "$_ram_u" "$_ram_t" "${_ram_u}M/${_ram_t}M")" "$NEON_RESET"
  fi
  if [ -n "$_dis_u" ] && [ -n "$_dis_t" ]; then
    printf '%s  DISCO   : %s%s\n' "$NEON_CYAN" "$(barra_uso "$_dis_u" "$_dis_t" "$(( _dis_u / 1024 ))G/$(( _dis_t / 1024 ))G")" "$NEON_RESET"
  fi
  if [ -n "$_cpu_carga" ]; then
    printf '%s  CPU     : carga %s (%s CPU)%s\n' "$NEON_CYAN" "$_cpu_carga" "$_cpu_n" "$NEON_RESET"
  fi
  linea_neon "$NEON_MAGENTA"
  printf '  SSH %s  HAPROXY %s  XRAY %s  NGINX %s\n' "$(estado_neon "$(servicio_estado ssh)")" "$(estado_neon "$(servicio_estado haproxy)")" "$(estado_neon "$(servicio_estado feerlicht-xray-vmess)")" "$(estado_neon "$(servicio_estado nginx)")"
  printf '  SSH-WS %s  SSL/TLS %s\n' "$(estado_neon "$(servicio_estado "ssh-ws")")" "$(estado_neon "$(servicio_estado haproxy)")"
  printf '  HCR %s  E-PROXY %s  SLOWDNS %s  HYSTERIA %s\n' "$(estado_neon "[OFF]")" "$(estado_neon "[OFF]")" "$(estado_neon "[OFF]")" "$(estado_neon "[OFF]")"
  printf '  WIREGUARD %s  ZIVPN %s  BADVPN %s\n' "$(estado_neon "[OFF]")" "$(estado_neon "[OFF]")" "$(estado_neon "[OFF]")"
  linea_neon "$NEON_CYAN"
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
