# FEERLICHT v3.6 - core/motor.sh
# Motor unificado HAProxy + SSH-WS (+ Xray opcional).
# v3.2: UN SOLO frontend multi_front (80 + 443) con ACLs por payload,
# como en el analisis de Golbert (05-haproxy.txt), pero con codigo
# propio. Los puertos 2082/8080 quedan como frontends extra
# opcionales que solo van a ssh-ws.
# v3.6 (del analisis de DARNIX en Lupita, 2026-12-03):
#   - SSH-2.0 crudo -> backend ssh_direct 127.0.0.1:2222 (sshd directo,
#     sin pasar por ssh-ws), como el bot_ftvpn_backend de DARNIX.
#   - Payload HTTP/GET -> ssh_ws 127.0.0.1:10015 (binario ssh-ws si
#     existe en /usr/bin/ssh-ws, si no el Python propio).
#   - sshd escucha en 22, 2222 y 2223 (como en Lupita).
#
#   multi_front  *:80, *:443 ssl crt <CERT_DIR>/<dominio>.pem
#     acl_ssh_raw (SSH-2.0) -> ssh_direct 127.0.0.1:2222
#     is_grpc_path -> grpc_router 127.0.0.1:10020 (send-proxy-v2)
#     is_vless / is_vmess / is_trojan / is_ss / is_xhttp -> Xray
#     is_custom_payload (HTTP/GET/...) -> ssh_ws 127.0.0.1:10015
#     resto -> ssh_ws 127.0.0.1:10015
#   grpc_front 127.0.0.1:10020 accept-proxy proto h2
#     /vmess-grpc -> 10011, /vless-grpc -> 10012, /trojan-grpc -> 10007
#   Backends Xray WS: vmess 10001, vless 10002, trojan 10003,
#   ss 10004 (reservado), vless-xhttp 10005.
# La config se escribe a <haproxy.cfg>.new, se valida con
# haproxy -c y SOLO entonces se mueve a su lugar (atomico). Si la
# validacion falla, se conserva la config anterior.

instalar_ws_proxy() {
  echo "--- Escribiendo proxy WS interno (127.0.0.1:10015,10080) ---"
  if [ "$DRYRUN" = "1" ]; then
    echo "[DRY-RUN] ssh-ws: binario /usr/bin/ssh-ws si existe, si no Python $WS_SOURCE a $WS_SCRIPT; crear ssh-ws.service."
    echo "[DRY-RUN] systemctl enable --now ssh-ws"
    return 0
  fi
  # v3.6 (DARNIX): si ya esta el binario /usr/bin/ssh-ws en el VPS
  # (copiado de Lupita con scp), se usa EL BINARIO, no el Python.
  # El servicio lo crea core/sshws.sh. NO se sobrescribe ni se
  # descarga el binario: el panel solo lo usa si ya esta ahi.
  if [ -x /usr/bin/ssh-ws ]; then
    echo "SSH-WS binario DARNIX en /usr/bin/ssh-ws: se usara el binario (v3.6)."
    activar_ssh_ws
    sleep 1
    echo "SSH-WS: $(servicio_estado ssh-ws)"
    if [ -x /usr/bin/ssh-ws-pro ]; then echo "SSH-WS-PRO: $(servicio_estado ssh-ws-pro)"; fi
    ss -tlnp 2>/dev/null | grep -E '10015|10080' || echo "Revisa los puertos con: ss -tlnp | grep -E '10015|10080'"
    return 0
  fi
  echo "SSH-WS Python (no hay /usr/bin/ssh-ws en este VPS)."
  if [ -f "$WS_SOURCE" ]; then
    cp "$WS_SOURCE" "$WS_SCRIPT"
  elif [ -f "$PANEL_DIR/core/ws_proxy.py" ]; then
    cp "$PANEL_DIR/core/ws_proxy.py" "$WS_SCRIPT"
  else
    echo "ERROR: no se encontro core/ws_proxy.py en $PANEL_DIR. Reinstala el panel."
    return 1
  fi
  chmod 755 "$WS_SCRIPT"
  activar_ssh_ws
  sleep 1
  echo "SSH-WS: $(servicio_estado ssh-ws)"
  ss -tlnp 2>/dev/null | grep -E '10015|10080' || echo "Revisa los puertos con: ss -tlnp | grep -E '10015|10080'"
}

asegurar_puertos_sshd() {
  # v3.6 (DARNIX en Lupita): sshd escucha en 22, 2222 y 2223.
  # El 2222 es a donde HAProxy manda el SSH-2.0 crudo (backend
  # ssh_direct). Se agregan solo las lineas que faltan, sin duplicar.
  echo "--- Asegurando puertos SSH 22, 2222 y 2223 ---"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] agregar Port 22 / 2222 / 2223 a /etc/ssh/sshd_config si faltan"; return 0; fi
  for _p in 22 2222 2223; do
    if ! grep -Eq "^[[:space:]]*Port[[:space:]]+$_p([[:space:]]|$)" /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null; then
      echo "Port $_p" >> /etc/ssh/sshd_config
      echo " [OK] Port $_p agregado a /etc/ssh/sshd_config."
    fi
  done
}

asegurar_password_auth() {
  # HTTP Custom usa contrasena: si PasswordAuthentication es no,
  # el 101 llega pero el login falla (paso en Ohio con una cuenta nueva).
  echo "--- Asegurando PasswordAuthentication yes ---"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] sed PasswordAuthentication yes + restart ssh"; asegurar_puertos_sshd; return 0; fi
  sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null || true
  if ! grep -rq '^PasswordAuthentication yes' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/ 2>/dev/null; then
    echo "PasswordAuthentication yes" >> /etc/ssh/sshd_config
  fi
  asegurar_puertos_sshd
  if sshd -t 2>/dev/null; then systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true; echo "SSH reiniciado con PasswordAuthentication yes."; else echo "AVISO: sshd -t fallo, no se reinicio SSH."; fi
}

# --- Certificado para HAProxy -------------------------------------------------
# Prioridad (como en el analisis 06-cert.txt, codigo propio):
#   1) Let's Encrypt valido (/etc/letsencrypt/live/<dominio>/)
#   2) cert ya guardado en /etc/feerlicht-panel-v3/cert/
#   3) autofirmado 10 anos (compatible CF Full/Flexible, "ideal Nube Naranja")
# El .pem de HAProxy es ${CERT_DIR}/${dominio}.pem; HAPROXY_PEM
# (/etc/haproxy/feerlicht.pem) se mantiene como copia para compatibilidad.

sincronizar_cert_haproxy() {
  local dom="${1:-$DOMAIN}" force_certbot="${2:-0}"
  local le_dir="/etc/letsencrypt/live/$dom"
  [ -n "$dom" ] || { echo "Sin dominio: no se puede sincronizar el certificado."; return 1; }
  mkdir -p "${CERT_DIR:-/etc/haproxy}" "$PANEL_CERT_DIR" 2>/dev/null || true
  if [ "$DRYRUN" = "1" ]; then
    echo "[DRY-RUN] sincronizar_cert_haproxy $dom (force=$force_certbot): LE -> existente -> autofirmado; hook 99-feerlicht-haproxy.sh"
    return 0
  fi
  if [ "$force_certbot" = "1" ] || [ ! -s "$le_dir/fullchain.pem" ]; then
    certbot certonly --standalone --preferred-challenges http \
      --non-interactive --agree-tos --keep-until-expiring \
      --cert-name "$dom" -m "admin@$dom" -d "$dom" >/dev/null 2>&1 || true
  fi
  if [ -s "$le_dir/fullchain.pem" ] && [ -s "$le_dir/privkey.pem" ]; then
    cat "$le_dir/fullchain.pem" "$le_dir/privkey.pem" > "${CERT_DIR}/$dom.pem"
    cp -f "$le_dir/fullchain.pem" "$PANEL_CERT_DIR/fullchain.crt"
    cp -f "$le_dir/privkey.pem" "$PANEL_CERT_DIR/private.key"
    cp -f "${CERT_DIR}/$dom.pem" "$HAPROXY_PEM" 2>/dev/null || true
    chmod 600 "${CERT_DIR}/$dom.pem" "$PANEL_CERT_DIR/private.key" "$HAPROXY_PEM" 2>/dev/null || true
    echo " [OK] Certificado SSL Let's Encrypt aplicado para $dom."
  elif [ -s "$PANEL_CERT_DIR/fullchain.crt" ] && [ -s "$PANEL_CERT_DIR/private.key" ]; then
    cat "$PANEL_CERT_DIR/fullchain.crt" "$PANEL_CERT_DIR/private.key" > "${CERT_DIR}/$dom.pem"
    cp -f "${CERT_DIR}/$dom.pem" "$HAPROXY_PEM" 2>/dev/null || true
    chmod 600 "${CERT_DIR}/$dom.pem" "$HAPROXY_PEM" 2>/dev/null || true
    echo " [OK] Certificado SSL existente en $PANEL_CERT_DIR aplicado."
  else
    openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
      -keyout /tmp/feerlicht-key.pem -out /tmp/feerlicht-cert.pem -subj "/CN=$dom" >/dev/null 2>&1
    cat /tmp/feerlicht-cert.pem /tmp/feerlicht-key.pem > "${CERT_DIR}/$dom.pem"
    cp -f "${CERT_DIR}/$dom.pem" "$HAPROXY_PEM" 2>/dev/null || true
    rm -f /tmp/feerlicht-key.pem /tmp/feerlicht-cert.pem
    chmod 600 "${CERT_DIR}/$dom.pem" "$HAPROXY_PEM" 2>/dev/null || true
    echo " [AVISO] Usando certificado autofirmado para $dom (compatible CF Full/Flexible)."
  fi
  # Hook de renovacion Certbot: al renovar, vuelve a armar el .pem
  # y recarga HAProxy. Nombre feerlicht, no golbert.
  mkdir -p /etc/letsencrypt/renewal-hooks/deploy
  cat > /etc/letsencrypt/renewal-hooks/deploy/99-feerlicht-haproxy.sh <<HOOKEOF
#!/bin/bash
DOM="$dom"
if [ -s "/etc/letsencrypt/live/\${DOM}/fullchain.pem" ] && [ -s "/etc/letsencrypt/live/\${DOM}/privkey.pem" ]; then
    cat "/etc/letsencrypt/live/\${DOM}/fullchain.pem" "/etc/letsencrypt/live/\${DOM}/privkey.pem" > "${CERT_DIR}/\${DOM}.pem"
    cp -f "${CERT_DIR}/\${DOM}.pem" "$HAPROXY_PEM" 2>/dev/null || true
    chmod 600 "${CERT_DIR}/\${DOM}.pem" "$HAPROXY_PEM" 2>/dev/null || true
    systemctl reload haproxy 2>/dev/null || systemctl restart haproxy 2>/dev/null
fi
HOOKEOF
  chmod +x /etc/letsencrypt/renewal-hooks/deploy/99-feerlicht-haproxy.sh
}

certificado_haproxy() {
  # certificado_haproxy <dominio>: alias historico, usa la prioridad
  # completa de sincronizar_cert_haproxy (LE -> existente -> autofirmado).
  sincronizar_cert_haproxy "${1:-$DOMAIN}" 0
}

# --- HAProxy: un solo frontend -----------------------------------------------
generar_haproxy_cfg() {
  local domain="${1:-$DOMAIN}" use_tfo="${2:-1}" tfo_opt="" cert_path cfg_new
  [[ "$use_tfo" -eq 1 ]] && tfo_opt=" tfo"
  mkdir -p "${CERT_DIR:-/etc/haproxy}" 2>/dev/null || true
  if [ -n "$domain" ] && [ -s "${CERT_DIR}/$domain.pem" ]; then
    cert_path="${CERT_DIR}/$domain.pem"
  elif [ -s "$HAPROXY_PEM" ]; then
    cert_path="$HAPROXY_PEM"
  else
    sincronizar_cert_haproxy "$domain" 0
    cert_path="${CERT_DIR}/$domain.pem"
    [ -s "$cert_path" ] || cert_path="$HAPROXY_PEM"
  fi
  cfg_new="${HAPROXY_CFG}.new"
  if [ "$DRYRUN" = "1" ]; then cfg_new="$DATA_DIR/haproxy.cfg.new"; fi
  cp "$HAPROXY_CFG" "$HAPROXY_CFG.bak-feerlicht" 2>/dev/null || true
  {
    echo "global"
    echo "    user haproxy"
    echo "    group haproxy"
    echo "    daemon"
    echo "    tune.bufsize 65536"
    echo "    tune.maxrewrite 16384"
    echo "    maxconn 20000"
    echo ""
    echo "defaults"
    echo "    mode tcp"
    echo "    option dontlognull"
    echo "    option tcp-smart-accept"
    echo "    option tcp-smart-connect"
    echo "    option splice-auto"
    echo "    timeout connect 5s"
    echo "    timeout client  24h"
    echo "    timeout server  24h"
    echo "    timeout tunnel  24h"
    echo ""
    echo "frontend multi_front"
    echo "    bind *:80${tfo_opt}"
    echo "    bind *:443${tfo_opt} ssl crt ${cert_path} alpn http/1.1,h2"
    echo "    mode tcp"
    echo "    tcp-request inspect-delay 300ms"
    echo "    tcp-request content accept if { req.len gt 0 }"
    echo ""
    echo "    acl acl_ssh_raw req.payload(0,7) -m bin 5353482d322e30"
    echo "    acl is_nigx req.payload(0,512) -m sub NIGX-RAY X-Pass:"
    echo "    acl is_custom_payload req.payload(0,20) -m reg -i (HTTP|GET|POST|PUT|OPTIONS|CONNECT|HEAD|NIGX)"
    echo "    acl is_grpc_path req.payload(0,512) -m sub /vless-grpc /vmess-grpc /trojan-grpc /ss-grpc"
    echo "    acl is_vless req.payload(0,512) -m sub \"/vless \" \"/vless?\""
    echo "    acl is_vmess req.payload(0,512) -m sub \"/vmess \" \"/vmess?\""
    echo "    acl is_trojan req.payload(0,512) -m sub \"/trojan \" \"/trojan?\""
    echo "    acl is_ss req.payload(0,512) -m sub \"/ss \" \"/ss?\""
    echo "    acl is_xhttp req.payload(0,512) -m sub \"/xhttp \" \"/xhttp?\" \"/xhttp/\""
    echo ""
    echo "    use_backend ssh_direct if acl_ssh_raw"
    echo "    use_backend ssh_ws if is_nigx"
    echo "    use_backend grpc_router if is_grpc_path"
    echo "    use_backend vless_ws if is_vless"
    echo "    use_backend vmess_ws if is_vmess"
    echo "    use_backend trojan_ws if is_trojan"
    echo "    use_backend ss_ws if is_ss"
    echo "    use_backend vless_xhttp if is_xhttp"
    echo "    use_backend ssh_ws if is_custom_payload"
    echo "    default_backend ssh_ws"
    echo ""
    echo "backend grpc_router"
    echo "    mode tcp"
    echo "    server loopback_h2 127.0.0.1:10020 send-proxy-v2"
    echo ""
    echo "frontend grpc_front"
    echo "    bind 127.0.0.1:10020 accept-proxy proto h2"
    echo "    mode http"
    echo "    acl is_vmess_grpc path_beg /vmess-grpc"
    echo "    acl is_vless_grpc path_beg /vless-grpc"
    echo "    acl is_trojan_grpc path_beg /trojan-grpc"
    echo "    use_backend vmess_grpc if is_vmess_grpc"
    echo "    use_backend vless_grpc if is_vless_grpc"
    echo "    use_backend trojan_grpc if is_trojan_grpc"
    echo "    default_backend vmess_grpc"
    echo ""
    # Backends TCP (los usa el frontend multi_front, modo tcp).
    # ssh_direct (v3.6, DARNIX): SSH-2.0 crudo directo a sshd:2222,
    # sin pasar por ssh-ws. Antes apuntaba a 127.0.0.1:22 y no lo
    # usaba ninguna regla; ahora si, con acl_ssh_raw.
    for _b in "ssh_ws 127.0.0.1:10015" "ssh_direct 127.0.0.1:2222" \
             "vless_ws 127.0.0.1:10002" "vmess_ws 127.0.0.1:10001" \
             "trojan_ws 127.0.0.1:10003" "ss_ws 127.0.0.1:10004" \
             "vless_xhttp 127.0.0.1:10005"; do
      set -- $_b
      echo "backend $1"
      echo "    mode tcp"
      echo "    server $1 $2 check"
      echo ""
    done
    # Backends gRPC: los usa grpc_front, que es modo http, asi que
    # estos backends TAMBIEN tienen que ser modo http. Con modo tcp
    # HAProxy rechaza la config: "tries to use incompatible tcp backend".
    for _b in "vmess_grpc 127.0.0.1:10011" "vless_grpc 127.0.0.1:10012" \
             "trojan_grpc 127.0.0.1:10007"; do
      set -- $_b
      echo "backend $1"
      echo "    mode http"
      echo "    server $1 $2 check"
      echo ""
    done
    # Frontends extra opcionales (2082/8080): solo van a ssh-ws.
    # No son el camino principal (80/443 lo son); si un puerto ya
    # esta en uso por otro servicio, ese frontend se salta al arrancar.
    for _p in ${WS_EXTRA_PORTS:-2082 8080}; do
      [ "$_p" = "80" ] && continue
      [ "$_p" = "443" ] && continue
      echo "frontend feerlicht_extra_$_p"
      echo "    bind *:$_p"
      echo "    mode tcp"
      echo "    default_backend ssh_ws"
      echo ""
    done
  } > "$cfg_new"
  if [ "$DRYRUN" = "1" ]; then
    echo "[DRY-RUN] Config HAProxy escrita en $cfg_new (sin validar con haproxy -c)."
    return 0
  fi
  if haproxy -c -f "$cfg_new" 2>/dev/null; then
    echo "Config HAProxy: OK (haproxy -c)."
    mv "$cfg_new" "$HAPROXY_CFG"
    systemctl enable haproxy 2>/dev/null || true
    systemctl restart haproxy 2>/dev/null || systemctl start haproxy 2>/dev/null || true
  else
    echo "ERROR: haproxy -c fallo. Se conserva la config anterior (y la nueva en $cfg_new)."
    return 1
  fi
  sleep 1
  echo "HAProxy: $(servicio_estado haproxy)"
  ss -tlnp 2>/dev/null | grep -E ':80|:443|:2082|:8080' || echo "Revisa los puertos con: ss -tlnp"
  return 0
}

instalar_haproxy() {
  # instalar_haproxy: instala el paquete y genera la config v3.2.
  echo "--- Escribiendo /etc/haproxy/haproxy.cfg (v3.6, un solo frontend) ---"
  if [ "$DRYRUN" = "1" ]; then generar_haproxy_cfg "$DOMAIN" 1; return $?; fi
  apt-get update -qq && apt-get install -y haproxy 2>/dev/null || true
  generar_haproxy_cfg "$DOMAIN" 1
}

liberar_puertos_80_443() {
  echo "[1/5] Liberando puertos 80/443..."
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] fuser -k 80/tcp 443/tcp; parar nginx/apache si los ocupan"; return 0; fi
  systemctl stop nginx apache2 2>/dev/null || true
  fuser -k 80/tcp 443/tcp 2>/dev/null || true
  sleep 1
}

motor_instalar() {
  titulo_submenu "MOTOR UNIFICADO: HAPROXY + XRAY + SSH-WS (v2.2)"
  printf '%s  HAProxy [%s]  V2Ray/Xray [%s]  SSH-WS [%s]%s\n' "$NEON_CYAN" "$(servicio_estado haproxy)" "$(servicio_estado feerlicht-xray-vmess)" "$(servicio_estado ssh-ws)" "$NEON_RESET"
  linea_fina_neon
  liberar_puertos_80_443
  echo "[2/5] Configurando certificado SSL..."
  certificado_haproxy "$DOMAIN"
  echo "[3/5] Instalando / Actualizando Xray Core (opcional, no bloquea)..."
  xray_instalar_core || echo "[x] Xray no se pudo instalar. SSH sigue funcionando sin el."
  echo "[4/5] Activando SSH-WS interno (10015,10080)..."
  instalar_ws_proxy
  asegurar_password_auth
  echo "[5/5] Configurando HAProxy Multi-Protocolo (un solo frontend)..."
  if instalar_haproxy; then echo "[OK] Motor instalado."; else echo "[x] HAProxy fallo, revisa la config. SSH directo (22) sigue funcionando."; fi
  echo ""
  echo "Estado final: SSH $(servicio_estado ssh)  HAPROXY $(servicio_estado haproxy)  SSH-WS $(servicio_estado ssh-ws)  XRAY $(servicio_estado feerlicht-xray-vmess)"
  echo "Si Xray quedo OFF, es el bug conocido de Xray 26.11.9: SSH"
  echo "sigue ON y las cuentas SSH funcionan igual."
  pausa
}

motor_reparar() {
  echo "Optimizando / Reparando Motor (Turbo DNS, conserva cuentas)..."
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] sysctl BBR + restart haproxy + restart ssh-ws"; pausa; return; fi
  sysctl -w net.core.default_qdisc=fq net.ipv4.tcp_congestion_control=bbr 2>/dev/null || true
  systemctl restart haproxy ssh-ws ssh-ws-pro 2>/dev/null || true
  xray_regenerar_todos 2>/dev/null || true
  echo "Motor reparado. Estado: HAPROXY $(servicio_estado haproxy)  SSH-WS $(servicio_estado ssh-ws)"
  pausa
}

menu_motor() {
  local op
  while true; do
    clear
    titulo_submenu "MOTOR UNIFICADO: HAPROXY + XRAY + SSH-WS (v2.2)"
    printf '%s  HAProxy [%s]  V2Ray/Xray [%s]  SSH-WS [%s]%s\n' "$NEON_CYAN" "$(servicio_estado haproxy)" "$(servicio_estado feerlicht-xray-vmess)" "$(servicio_estado ssh-ws)" "$NEON_RESET"
    linea_neon "$NEON_CYAN"
    opcion_neon 1 "Instalar / Actualizar Motor"
    opcion_neon 2 "Optimizar / Reparar Motor (Turbo DNS, Conserva Cuentas)"
    opcion_neon 3 "Renovar Certificado SSL / Cambiar Subdominio HAProxy"
    opcion_neon 0 "Volver"
    pie_submenu
    printf '%sSelecciona una opcion: %s' "$NEON_BOLD$NEON_YELLOW" "$NEON_RESET"
    read -r op
    case "$op" in
      1) motor_instalar ;;
      2) motor_reparar ;;
      3) dominio_configurar ;;
      0|"") return ;;
      *) echo "Opcion no valida."; pausa ;;
    esac
  done
}

# --- Xray (opcional, nunca bloquea SSH) --------------------------------------
# Un proceso por protocolo, como DARNIX: configs en
# /etc/xray/<proto>/config.json, servicios feerlicht-xray-<proto>.
# Puertos: VMess 10001 (+gRPC 10011), VLESS 10002 (+gRPC 10012, +xhttp 10005),
# Trojan 10003 (+gRPC 10007). Rutas WS: /vmess-ws, /vless-ws, /trojan-ws.

# --- Nombres estilo Golbert (wrappers, codigo propio) -------------------------
activar_ssh_ws() {
  # activar_ssh_ws: si esta core/sshws.sh, lo usa para crear el
  # servicio ssh-ws; luego daemon-reload + enable --now + restart.
  # v3.6: si tambien existe /usr/bin/ssh-ws-pro, crea la segunda
  # instancia en 10080 (ssh-ws-pro.service).
  if [ -f "${CORE_DIR:-$PANEL_DIR/core}/sshws.sh" ]; then
    bash "${CORE_DIR:-$PANEL_DIR/core}/sshws.sh" install >/dev/null 2>&1 || true
    if [ -x /usr/bin/ssh-ws-pro ]; then
      bash "${CORE_DIR:-$PANEL_DIR/core}/sshws.sh" install-pro >/dev/null 2>&1 || true
    fi
  fi
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] systemctl daemon-reload; enable --now ssh-ws [ssh-ws-pro]; restart ssh-ws [ssh-ws-pro]"; return 0; fi
  systemctl daemon-reload 2>/dev/null || true
  systemctl enable --now ssh-ws >/dev/null 2>&1 || true
  systemctl restart ssh-ws >/dev/null 2>&1 || true
  if [ -x /usr/bin/ssh-ws-pro ]; then
    systemctl enable --now ssh-ws-pro >/dev/null 2>&1 || true
    systemctl restart ssh-ws-pro >/dev/null 2>&1 || true
  fi
  echo "SSH-WS: $(servicio_estado ssh-ws)"
}
install_engine() { motor_instalar; }
repair_engine() { motor_reparar; }
uninstall_engine() {
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] stop/disable haproxy, ssh-ws, feerlicht-xray-*"; return 0; fi
  systemctl stop haproxy ssh-ws ssh-ws-pro feerlicht-xray-vmess feerlicht-xray-vless feerlicht-xray-trojan 2>/dev/null || true
  systemctl disable haproxy ssh-ws ssh-ws-pro feerlicht-xray-vmess feerlicht-xray-vless feerlicht-xray-trojan 2>/dev/null || true
  echo "Motor detenido y desactivado (las cuentas se conservan)."
}
instalar_stunnel() {
  echo "Stunnel NO se instala en v3 (stub): Fernando usa SSH directo y"
  echo "SSL/TLS por HAProxy en el 443. Si algun dia lo pides, se agrega aqui."
  return 0
}
desinstalar_stunnel() { echo "Stunnel no esta instalado en v3."; return 0; }
reiniciar_stunnel() { echo "Stunnel no esta instalado en v3."; return 0; }
