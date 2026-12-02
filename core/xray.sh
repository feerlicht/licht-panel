# FEERLICHT v3.2 - core/xray.sh
# Xray opcional, un proceso por protocolo (como DARNIX).
# VMess 10001 /vmess-ws, VLESS 10002 /vless-ws, Trojan 10003 /trojan-ws.
# Siempre se prueba con: xray run -test -format json -c
# Si Xray falla, avisa y SSH sigue ON: nunca bloquea el motor.

xray_bin() {
  if [ -x /usr/local/bin/xray ]; then echo "/usr/local/bin/xray";
  elif command -v xray >/dev/null 2>&1; then command -v xray;
  else echo ""; fi
}

xray_instalar_core() {
  if [ -n "$(xray_bin)" ]; then echo "Xray ya instalado: $(xray_bin)"; return 0; fi
  if [ "$DRYRUN" = "1" ]; then
    echo "[DRY-RUN] bash -c \"\$(curl -4 -fsSL https://github.com/XTLS/Xray-install/raw/main/install-release.sh)\" @ install"
    echo "[DRY-RUN] sed -i 's/User=nobody/User=root/g' /etc/systemd/system/xray.service; systemctl daemon-reload"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1; then apt-get update -qq && apt-get install -y curl unzip 2>/dev/null || true; fi
  echo "Descargando instalador oficial de Xray (XTLS/Xray-install)..."
  # Como Golbert install_engine(): instalador oficial, IPv4, fail-fast.
  if bash -c "$(curl -4 -fsSL https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install 2>&1 | tail -n 5; then
    # El servicio que instala el script corre como nobody: Golbert lo
    # cambia a root para que pueda leer los configs de /etc/xray.
    if [ -f /etc/systemd/system/xray.service ]; then
      sed -i 's/User=nobody/User=root/g' /etc/systemd/system/xray.service 2>/dev/null || true
      systemctl daemon-reload 2>/dev/null || true
    fi
    echo "Xray instalado: $(xray_bin)"
    return 0
  fi
  echo "[x] No se pudo instalar Xray. SSH sigue funcionando."
  return 1
}

xray_test_config() {
  # SIEMPRE con -format json: Xray 26.11.9 no detecta el formato
  # de un archivo .new y sin eso la prueba falla aunque el JSON
  # este bien (bug que rompio Golbert en Ohio).
  local cfg="$1" bin
  bin="$(xray_bin)"
  [ -n "$bin" ] || { echo "[x] No hay binario xray."; return 1; }
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] $bin run -test -format json -c $cfg"; return 0; fi
  "$bin" run -test -format json -c "$cfg" 2>&1 | tail -n 3
  return "${PIPESTATUS[0]}"
}

xray_clientes_json() {
  # xray_clientes_json <proto> -> fragmento JSON de clientes, o ""
  local proto="$1" first=1 out=""
  [ -s "$XRAY_FILE" ] || { echo ""; return; }
  while IFS='|' read -r p n u _e s _c; do
    [ "$p" = "$proto" ] || continue
    [ "$s" = "activo" ] || continue
    if [ "$first" = "1" ]; then first=0; else out="$out,"; fi
    if [ "$proto" = "trojan" ]; then out="$out{\"password\":\"$u\",\"level\":8}";
    elif [ "$proto" = "vless" ]; then out="$out{\"id\":\"$u\",\"level\":8}";
    else out="$out{\"id\":\"$u\",\"alterId\":0,\"level\":8}"; fi
  done < "$XRAY_FILE"
  echo "$out"
}


xray_apply_tmp() {
  # xray_apply_tmp <cfg.new> <cfg>: prueba el .new con -format json
  # (Xray 26.11.9 no detecta el formato de un .new sin ese flag) y
  # SOLO si pasa lo mueve a su lugar. Si falla, se conserva la
  # config anterior y se deja el .new para revisarlo.
  local nuevo="$1" destino="$2"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] xray run -test -format json -c $nuevo -> mv a $destino"; mv "$nuevo" "$destino" 2>/dev/null || true; return 0; fi
  if xray_test_config "$nuevo"; then
    mv "$nuevo" "$destino"
    chmod 600 "$destino"
    echo "[OK] Config validada y aplicada: $destino"
    return 0
  else
    echo "[x] Xray rechazo la configuracion generada. Conservando config anterior ($destino)."
    echo "    (Bug conocido de Xray 26.11.9 con archivos .new. SSH sigue ON.)"
    return 1
  fi
}

xray_regenerar() {
  # xray_regenerar <proto> <puerto> <ruta>: escribe la config a
  # <cfg>.new, la valida con xray_apply_tmp() y solo entonces la
  # aplica. Log/dns/policy como en el analisis 08-xray.txt.
  local proto="$1" puerto="$2" ruta="$3" cfg cfg_new clientes
  cfg="$XRAY_DIR/$proto/config.json"
  cfg_new="$cfg.new"
  clientes="$(xray_clientes_json "$proto")"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] Regenerar $cfg ($proto, puerto $puerto, path $ruta)"; return 0; fi
  mkdir -p "$XRAY_DIR/$proto" /var/log/xray
  [ -s "$cfg" ] && cp -f "$cfg" "$cfg.bak" 2>/dev/null || true
  local log_json='"log": {"access": "/var/log/xray/access.log", "error": "/var/log/xray/error.log", "loglevel": "warning"}'
  local dns_json='"dns": {"queryStrategy": "UseIPv4", "disableCache": false, "disableFallback": false, "disableFallbackIfMatch": true, "servers": ["tcp+local://1.1.1.1", "tcp+local://1.0.0.1", "tcp+local://8.8.8.8", "tcp+local://8.8.4.4", "1.1.1.1", "8.8.8.8", "9.9.9.9"]}'
  local policy_json='"policy": {"levels": {"0": {"handshake": 4, "connIdle": 600, "uplinkOnly": 2, "downlinkOnly": 5, "statsUserUplink": false, "statsUserDownlink": false, "bufferSize": 512}}, "system": {"statsInboundUplink": false, "statsInboundDownlink": false}}'
  local outbounds='"outbounds": [{"protocol": "freedom", "tag": "direct"}, {"protocol": "blackhole", "tag": "block"}]'
  local routing='"routing": {"rules": [{"type": "field", "ip": ["geoip:private"], "outboundTag": "block"}]}'
  if [ "$proto" = "trojan" ]; then
    cat > "$cfg_new" <<EOF
{
  $log_json,
  $dns_json,
  $policy_json,
  "inbounds": [
    {"listen": "127.0.0.1", "port": 10003, "protocol": "trojan", "settings": {"clients": [$clientes]}, "streamSettings": {"network": "ws", "wsSettings": {"path": "/trojan-ws", "headers": {"Host": "${DOMAIN:-$VPS_IP}"}}}},
    {"listen": "127.0.0.1", "port": 10007, "protocol": "trojan", "settings": {"clients": [$clientes]}, "streamSettings": {"network": "grpc", "grpcSettings": {"serviceName": "trojan-grpc"}}}
  ],
  $outbounds,
  $routing
}
EOF
  elif [ "$proto" = "vless" ]; then
    cat > "$cfg_new" <<EOF
{
  $log_json,
  $dns_json,
  $policy_json,
  "inbounds": [
    {"listen": "127.0.0.1", "port": 10002, "protocol": "vless", "settings": {"clients": [$clientes], "decryption": "none"}, "streamSettings": {"network": "ws", "wsSettings": {"path": "/vless-ws", "headers": {"Host": "${DOMAIN:-$VPS_IP}"}}}},
    {"listen": "127.0.0.1", "port": 10012, "protocol": "vless", "settings": {"clients": [$clientes], "decryption": "none"}, "streamSettings": {"network": "grpc", "grpcSettings": {"serviceName": "vless-grpc"}}},
    {"listen": "127.0.0.1", "port": 10005, "protocol": "vless", "settings": {"clients": [$clientes], "decryption": "none"}, "streamSettings": {"network": "xhttp", "xhttpSettings": {"path": "/xhttp", "host": "${DOMAIN:-$VPS_IP}"}}}
  ],
  $outbounds,
  $routing
}
EOF
  else
    # VMess: sin "decryption" (Xray lo rechaza en VMess) y con alterId 0
    # en los clientes (ver xray_clientes_json). gRPC en 10011.
    cat > "$cfg_new" <<EOF
{
  $log_json,
  $dns_json,
  $policy_json,
  "inbounds": [
    {"listen": "127.0.0.1", "port": 10001, "protocol": "vmess", "settings": {"clients": [$clientes]}, "streamSettings": {"network": "ws", "wsSettings": {"path": "/vmess-ws", "headers": {"Host": "${DOMAIN:-$VPS_IP}"}}}},
    {"listen": "127.0.0.1", "port": 10011, "protocol": "vmess", "settings": {"clients": [$clientes]}, "streamSettings": {"network": "grpc", "grpcSettings": {"serviceName": "vmess-grpc"}}}
  ],
  $outbounds,
  $routing
}
EOF
  fi
  echo "Config $proto generada en $cfg_new, validando..."
  if xray_apply_tmp "$cfg_new" "$cfg"; then
    systemctl restart "feerlicht-xray-$proto" 2>/dev/null || systemctl start "feerlicht-xray-$proto" 2>/dev/null || true
    return 0
  else
    return 1
  fi
}

xray_regenerar_todos() {
  xray_regenerar vmess 10001 /vmess-ws || true
  xray_regenerar vless 10002 /vless-ws || true
  xray_regenerar trojan 10003 /trojan-ws || true
}

xray_servicio() {
  # Crea el servicio systemd de un protocolo (si no existe).
  local proto="$1"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] Crear servicio feerlicht-xray-$proto"; return 0; fi
  cat > "/etc/systemd/system/feerlicht-xray-$proto.service" <<EOF
[Unit]
Description=Feerlicht Xray $proto
After=network.target
[Service]
ExecStart=$(xray_bin) run -config $XRAY_DIR/$proto/config.json
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable "feerlicht-xray-$proto" 2>/dev/null || true
}

xray_guardar() {
  local proto="$1" nombre="$2" uuid="$3" expiracion="$4" estado="$5"
  grep -v "^${proto}|${nombre}|" "$XRAY_FILE" > "$XRAY_FILE.tmp" 2>/dev/null || true
  mv "$XRAY_FILE.tmp" "$XRAY_FILE"
  echo "${proto}|${nombre}|${uuid}|${expiracion}|${estado}|$(date +%Y-%m-%d)" >> "$XRAY_FILE"
  chmod 600 "$XRAY_FILE" 2>/dev/null || true
}

xray_buscar() { grep "^${1}|${2}|" "$XRAY_FILE" 2>/dev/null | head -n 1; }

xray_link() {
  # xray_link <proto> <nombre> <uuid>: link por defecto (sin TLS en
  # VMess/VLESS puerto 80, con TLS en Trojan 443). Ver tambien los
  # generadores generar_link_*_tls/ntls/grpc/xhttp.
  local proto="$1" nombre="$2" uuid="$3"
  case "$proto" in
    vmess) generar_link_vmess_ntls "$nombre" "$uuid" ;;
    vless) generar_link_vless_ntls "$nombre" "$uuid" ;;
    trojan)
      generar_link_trojan_ws_tls "$nombre" "$uuid"
      echo "(Trojan usa 443 con TLS: el certificado debe ser para ${DOMAIN:-$VPS_IP}.)"
      ;;
  esac
}

xray_crear() {
  local proto="$1" nombre dias expiracion uuid
  if [ -z "$(xray_bin)" ]; then
    echo ""
    echo "El Motor Xray no esta instalado. Para crear estas cuentas,"
    echo "debes instalar primero el Motor HAProxy TCP desde la"
    echo "Opcion 4 del menu principal."
    pausa; return
  fi
  read -r -p "Nombre de la cuenta $proto: " nombre
  if ! usuario_valido "$nombre"; then echo "Nombre no valido."; pausa; return; fi
  if [ -n "$(xray_buscar "$proto" "$nombre")" ]; then echo "Ese nombre ya existe."; pausa; return; fi
  read -r -p "Dias de duracion [Enter = 30]: " dias
  dias="${dias:-30}"
  if ! es_numero "$dias"; then echo "Dias no validos."; pausa; return; fi
  expiracion="$(fecha_mas_dias "$dias")"
  if [ "$proto" = "trojan" ]; then
    read -r -s -p "Contrasena Trojan: " uuid; echo ""
    [ -n "$uuid" ] || { echo "Contrasena vacia."; pausa; return; }
  else
    uuid="$(cat /proc/sys/kernel/random/uuid)"
  fi
  xray_guardar "$proto" "$nombre" "$uuid" "$expiracion" "activo"
  xray_servicio "$proto"
  if ! xray_regenerar "$proto" "$(case "$proto" in vmess) echo 10001;; vless) echo 10002;; trojan) echo 10003;; esac)" "$(case "$proto" in vmess) echo /vmess-ws;; vless) echo /vless-ws;; trojan) echo /trojan-ws;; esac)"; then
    echo "La cuenta quedo guardada, pero Xray no arranco con ella."
    echo "SSH sigue funcionando. Revisa el log de Xray y vuelve a intentar."
  fi
  echo ""
  echo "  [OK] Cuenta $proto creada: $nombre (vence $expiracion)"
  echo "  Link:"
  xray_link "$proto" "$nombre" "$uuid"
  echo "  En HTTP Injector: V2Ray/Xray > Protocolo $proto, Host $VPS_IP,"
  echo "  Puerto 80 (VMess/VLESS) o 443 (Trojan), Red WebSocket,"
  echo "  Ruta $(case "$proto" in vmess) echo /vmess-ws;; vless) echo /vless-ws;; trojan) echo /trojan-ws;; esac), Host ${DOMAIN:-$VPS_IP}."
  pausa
}

xray_eliminar() {
  local proto nombre
  read -r -p "Protocolo (vmess/vless/trojan): " proto
  read -r -p "Nombre a eliminar: " nombre
  [ -n "$(xray_buscar "$proto" "$nombre")" ] || { echo "No esta en el registro."; pausa; return; }
  grep -v "^${proto}|${nombre}|" "$XRAY_FILE" > "$XRAY_FILE.tmp" 2>/dev/null || true
  mv "$XRAY_FILE.tmp" "$XRAY_FILE"
  xray_regenerar "$proto" "$(case "$proto" in vmess) echo 10001;; vless) echo 10002;; trojan) echo 10003;; esac)" "$(case "$proto" in vmess) echo /vmess-ws;; vless) echo /vless-ws;; trojan) echo /trojan-ws;; esac)" || true
  echo "Cuenta $proto/$nombre eliminada."
  pausa
}

xray_lista() {
  echo "=============================================================="
  echo "  LISTA DE CUENTAS XRAY / V2RAY"
  echo "=============================================================="
  if [ ! -s "$XRAY_FILE" ]; then echo "No hay cuentas Xray registradas."; pausa; return; fi
  printf "%-8s %-16s %-12s %-9s %-10s\n" "PROTO" "NOMBRE" "EXPIRA" "DIAS" "ESTADO"
  while IFS='|' read -r p n _u e s _c; do
    [ -n "$p" ] || continue
    printf "%-8s %-16s %-12s %-9s %-10s\n" "$p" "$n" "$e" "$(dias_restantes "$e")" "$s"
  done < "$XRAY_FILE"
  pausa
}


# --- Generadores de links (codigo propio, formato estandar) ------------------
# tls  = puerto 443 con TLS (SNI = dominio). ntls = puerto 80 sin TLS.
# grpc = puerto 443 TLS, red gRPC, serviceName <proto>-grpc.
# xhttp = VLESS por XHTTP en el puerto 80, ruta /xhttp.
xray_vmess_json_b64() {
  # xray_vmess_json_b64 <nombre> <uuid> <tls|ntls|grpc> -> vmess://...
  local nombre="$1" uuid="$2" modo="${3:-ntls}" dom="${DOMAIN:-$VPS_IP}"
  local port="80" tls="" net="ws" path="/vmess-ws"
  case "$modo" in
    tls) port="443"; tls="tls" ;;
    grpc) port="443"; tls="tls"; net="grpc"; path="vmess-grpc" ;;
  esac
  if command -v python3 >/dev/null 2>&1; then
    python3 -c "import base64,json,sys; print('vmess://'+base64.b64encode(json.dumps({'v':'2','ps':sys.argv[1],'add':sys.argv[2],'port':sys.argv[3],'id':sys.argv[4],'aid':'0','scy':'auto','net':sys.argv[5],'type':'none','host':sys.argv[2],'path':sys.argv[6],'tls':sys.argv[7]},separators=(',',':')).encode()).decode())" "$nombre" "$dom" "$port" "$uuid" "$net" "$path" "$tls"
  else
    echo "(instala python3 para generar el link vmess)"
  fi
}
generar_link_vmess_ntls() { xray_vmess_json_b64 "$1" "$2" ntls; }
generar_link_vmess_tls() { xray_vmess_json_b64 "$1" "$2" tls; }
generar_link_vmess_grpc() { xray_vmess_json_b64 "$1" "$2" grpc; }
generar_link_vless_ntls() { echo "vless://$2@${DOMAIN:-$VPS_IP}:80?encryption=none&security=none&type=ws&host=${DOMAIN:-$VPS_IP}&path=%2Fvless-ws#$1"; }
generar_link_vless_tls() { echo "vless://$2@${DOMAIN:-$VPS_IP}:443?encryption=none&security=tls&sni=${DOMAIN:-$VPS_IP}&type=ws&host=${DOMAIN:-$VPS_IP}&path=%2Fvless-ws#$1"; }
generar_link_vless_grpc() { echo "vless://$2@${DOMAIN:-$VPS_IP}:443?encryption=none&security=tls&sni=${DOMAIN:-$VPS_IP}&type=grpc&serviceName=vless-grpc#$1"; }
generar_link_vless_xhttp() { echo "vless://$2@${DOMAIN:-$VPS_IP}:80?encryption=none&security=none&type=xhttp&host=${DOMAIN:-$VPS_IP}&path=%2Fxhttp#$1"; }
generar_link_trojan_ws_ntls() { echo "trojan://$2@${DOMAIN:-$VPS_IP}:80?security=none&type=ws&path=%2Ftrojan-ws&host=${DOMAIN:-$VPS_IP}#$1"; }
generar_link_trojan_ws_tls() { echo "trojan://$2@${DOMAIN:-$VPS_IP}:443?security=tls&type=ws&path=%2Ftrojan-ws&host=${DOMAIN:-$VPS_IP}&sni=${DOMAIN:-$VPS_IP}#$1"; }
generar_link_trojan_grpc() { echo "trojan://$2@${DOMAIN:-$VPS_IP}:443?security=tls&type=grpc&serviceName=trojan-grpc&sni=${DOMAIN:-$VPS_IP}#$1"; }

# --- Fichas y listas por protocolo -------------------------------------------
xray_ficha() {
  # xray_ficha <proto> <nombre>: muestra la cuenta y sus links.
  local proto="$1" nombre="$2" fila uuid exp
  fila="$(xray_buscar "$proto" "$nombre")"
  [ -n "$fila" ] || { echo "No hay cuenta $proto/$nombre."; return 1; }
  uuid="$(echo "$fila" | cut -d'|' -f3)"; exp="$(echo "$fila" | cut -d'|' -f4)"
  echo "  Cuenta $proto: $nombre (vence $exp, quedan $(dias_restantes "$exp"))"
  echo "  Dominio: ${DOMAIN:-$VPS_IP}"
  case "$proto" in
    vmess)
      echo "  WS sin TLS (80):"; generar_link_vmess_ntls "$nombre" "$uuid"
      echo "  WS con TLS (443):"; generar_link_vmess_tls "$nombre" "$uuid"
      echo "  gRPC (443):"; generar_link_vmess_grpc "$nombre" "$uuid" ;;
    vless)
      echo "  WS sin TLS (80):"; generar_link_vless_ntls "$nombre" "$uuid"
      echo "  WS con TLS (443):"; generar_link_vless_tls "$nombre" "$uuid"
      echo "  gRPC (443):"; generar_link_vless_grpc "$nombre" "$uuid"
      echo "  XHTTP (80):"; generar_link_vless_xhttp "$nombre" "$uuid" ;;
    trojan)
      echo "  WS con TLS (443):"; generar_link_trojan_ws_tls "$nombre" "$uuid"
      echo "  WS sin TLS (80):"; generar_link_trojan_ws_ntls "$nombre" "$uuid"
      echo "  gRPC (443):"; generar_link_trojan_grpc "$nombre" "$uuid" ;;
  esac
}
mostrar_ficha_vmess() { xray_ficha vmess "$1"; }
mostrar_ficha_vless() { xray_ficha vless "$1"; }
mostrar_ficha_trojan() { xray_ficha trojan "$1"; }
mostrar_ficha_xhttp() { xray_ficha vless "$1"; echo "  (XHTTP es VLESS por /xhttp, ver link XHTTP arriba.)"; }
xray_listar_proto() {
  local proto="$1"
  echo "--- $proto ---"
  if [ ! -s "$XRAY_FILE" ]; then echo "(sin cuentas)"; return; fi
  while IFS='|' read -r pr n _u e s _c; do
    [ "$pr" = "$proto" ] || continue
    printf "  %-16s vence %-12s (%s) %s\n" "$n" "$e" "$(dias_restantes "$e")" "$s"
  done < "$XRAY_FILE"
}
listar_usuarios_vmess() { xray_listar_proto vmess; }
listar_usuarios_vless() { xray_listar_proto vless; }
listar_usuarios_trojan() { xray_listar_proto trojan; }
listar_usuarios_xhttp() { xray_listar_proto vless; }
xray_renovar_proto() {
  local proto="$1" nombre="$2" dias="$3" fila exp
  fila="$(xray_buscar "$proto" "$nombre")"
  [ -n "$fila" ] || { echo "No hay cuenta $proto/$nombre."; return 1; }
  exp="$(fecha_mas_dias "$dias")"
  awk -F'|' -v p="$proto" -v n="$nombre" -v e="$exp" 'BEGIN{OFS="|"} $1==p && $2==n{$4=e; $5="activo"} {print}' "$XRAY_FILE" > "$XRAY_FILE.tmp" && mv "$XRAY_FILE.tmp" "$XRAY_FILE"
  chmod 600 "$XRAY_FILE"
  echo "Cuenta $proto/$nombre renovada: vence $exp."
}
renovar_vmess() { xray_renovar_proto vmess "$1" "${2:-30}"; }
renovar_vless() { xray_renovar_proto vless "$1" "${2:-30}"; }
renovar_trojan() { xray_renovar_proto trojan "$1" "${2:-30}"; }
renovar_xhttp() { xray_renovar_proto vless "$1" "${2:-30}"; }
xray_eliminar_proto() {
  local proto="$1" nombre="$2"
  [ -n "$(xray_buscar "$proto" "$nombre")" ] || { echo "No hay cuenta $proto/$nombre."; return 1; }
  grep -v "^${proto}|${nombre}|" "$XRAY_FILE" > "$XRAY_FILE.tmp" 2>/dev/null || true
  mv "$XRAY_FILE.tmp" "$XRAY_FILE"
  escribir_xray_config_optimizado "$proto" || true
  echo "Cuenta $proto/$nombre eliminada."
}
eliminar_vmess() { xray_eliminar_proto vmess "$1"; }
eliminar_vless() { xray_eliminar_proto vless "$1"; }
eliminar_trojan() { xray_eliminar_proto trojan "$1"; }
eliminar_xhttp() { xray_eliminar_proto vless "$1"; }

menu_xray() {
  local op
  while true; do
    clear
    echo "=============================================================="
    echo "  ADMINISTRACION XRAY / V2RAY"
    echo "=============================================================="
    echo "  Motor Xray: $(servicio_estado feerlicht-xray-vmess)  Binario: $(xray_bin)"
    echo "  VMESS: $(contar_xray vmess)  VLESS: $(contar_xray vless)  TROJAN: $(contar_xray trojan)"
    echo "=============================================================="
    echo "  [1] Crear cuenta VMess"
    echo "  [2] Crear cuenta VLESS"
    echo "  [3] Crear cuenta Trojan"
    echo "  [4] Eliminar cuenta Xray"
    echo "  [5] Lista de cuentas Xray"
    echo "  [6] Instalar / Actualizar Xray Core"
    echo "  [7] Regenerar configs Xray (todos los protocolos)"
    echo "  [8] Ver ficha / links de una cuenta"
    echo "  [9] Renovar cuenta Xray"
    echo "  [0] Volver"
    echo "=============================================================="
    read -r -p "Selecciona una opcion: " op
    case "$op" in
      1) xray_crear vmess ;;
      2) xray_crear vless ;;
      3) xray_crear trojan ;;
      4) xray_eliminar ;;
      5) xray_lista ;;
      6) xray_instalar_core; pausa ;;
      7) xray_regenerar_todos; pausa ;;
      8)
        read -r -p "Protocolo (vmess/vless/trojan): " _p
        read -r -p "Nombre: " _n
        xray_ficha "$_p" "$_n"; pausa ;;
      9)
        read -r -p "Protocolo (vmess/vless/trojan): " _p
        read -r -p "Nombre: " _n
        read -r -p "Dias a sumar [Enter = 30]: " _d
        xray_renovar_proto "$_p" "$_n" "${_d:-30}"; pausa ;;
      0|"") return ;;
      *) echo "Opcion no valida."; pausa ;;
    esac
  done
}

# --- Dominio, SSL, Panel Web, Bot --------------------------------------------
# Orden Cloudflare (como Fernando lo pidio): 1) registro A en GRIS
# (Solo DNS) para que el certificado se pueda sacar, 2) configurar
# el dominio en el panel, 3) volver a NARANJA (Proxied) para usar
# HTTP Custom. Si el dominio ya esta en Proxied, Let's Encrypt no
# puede verificarlo: se ofrece SSL autofirmado (ideal Nube Naranja).

# --- Nombres estilo Golbert (wrappers, codigo propio) -------------------------
escribir_xray_config_optimizado() {
  # escribir_xray_config_optimizado [proto]: regenera ese protocolo
  # con su puerto y ruta correctos (antes llamaba a xray_regenerar
  # sin puerto y sin ruta). Sin argumento, regenera los tres.
  local proto="${1:-}"
  if [ -z "$proto" ]; then xray_regenerar_todos; return; fi
  case "$proto" in
    vmess) xray_regenerar vmess 10001 /vmess-ws ;;
    vless) xray_regenerar vless 10002 /vless-ws ;;
    trojan) xray_regenerar trojan 10003 /trojan-ws ;;
    *) echo "Protocolo no valido: $proto (vmess/vless/trojan)."; return 1 ;;
  esac
}
