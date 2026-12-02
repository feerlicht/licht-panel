# FEERLICHT v3.2 - core/ssl_domain.sh
# Dominio y SSL. Orden Cloudflare: GRIS (Solo DNS) -> configurar
# dominio en el panel -> NARANJA (Proxied). Si esta en Proxied,
# SSL autofirmado de 10 anos; si esta en gris, Let's Encrypt.

dns_resuelve() {
  # dns_resuelve <dominio> -> primera IPv4 que resuelve, o vacio.
  local dom="$1" ip=""
  if command -v dig >/dev/null 2>&1; then
    ip="$(dig +short "$dom" @1.1.1.1 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -n 1)"
  fi
  if [ -z "$ip" ]; then ip="$(getent hosts "$dom" 2>/dev/null | awk '{print $1}' | head -n 1)"; fi
  echo "$ip"
}

es_ip_cloudflare() {
  case "$1" in
    104.21.*|172.67.*|104.18.*|104.16.*|104.17.*|104.19.*|104.20.*|104.22.*|104.24.*|104.25.*|104.26.*|104.27.*|172.64.*|172.65.*|172.66.*) return 0 ;;
    *) return 1 ;;
  esac
}

dominio_configurar() {
  local dominio resuelve usar_auto
  echo "=============================================================="
  echo "  GESTOR DE DOMINIO Y CERTIFICADO SSL"
  echo "=============================================================="
  echo "  Dominio actual: ${DOMAIN:-sin configurar}"
  echo "  [1] Configurar Nuevo Subdominio y Certificar SSL"
  echo "  [2] Re-certificar / Renovar Subdominio actual"
  echo "  [3] Ver Estado y Dias Restantes"
  echo "  [4] Activar / Reparar Hook de Auto-Renovacion Certbot"
  echo "  [0] Volver"
  echo "--------------------------------------------------------------"
  read -r -p "Selecciona una opcion: " op
  case "$op" in
    1)
      read -r -p "Subdominio (ej. digital.tudominio.com): " dominio
      if ! dominio_valido "$dominio"; then echo "Dominio no valido."; pausa; return; fi
      resuelve="$(dns_resuelve "$dominio")"
      echo "DNS de $dominio: ${resuelve:-sin respuesta}"
      if [ -z "$resuelve" ]; then
        echo "PARADO: el dominio no resuelve. Crea el registro A en"
        echo "Cloudflare apuntando a $VPS_IP y espera unos minutos."
        pausa; return
      fi
      if es_ip_cloudflare "$resuelve"; then
        echo ""
        echo "AVISO: $dominio resuelve a IPs de Cloudflare ($resuelve),"
        echo "no a la IP directa de esta VPS ($VPS_IP)."
        echo "Let's Encrypt no puede verificarlo en Proxied."
        read -r -p "Usar el dominio igual usando SSL autofirmado (ideal Nube Naranja)? (s/n): " usar_auto
        case "$usar_auto" in
          s|S|si|SI)
            DOMAIN="$dominio"; guardar_config
            certificado_autofirmado "$dominio"
            echo "Dominio guardado con SSL autofirmado. Ya puedes"
            echo "dejar Cloudflare en NARANJA (Proxied) para HTTP Custom."
            ;;
          *) echo "Cancelado. Pon el registro en GRIS (Solo DNS) y vuelve a intentar." ;;
        esac
        pausa; return
      fi
      if [ "$resuelve" != "$VPS_IP" ]; then
        echo "PARADO: $dominio apunta a $resuelve, no a esta VPS ($VPS_IP)."
        echo "Corrige el registro A en Cloudflare y vuelve a intentar."
        pausa; return
      fi
      echo "DNS correcto: $dominio -> $VPS_IP"
      DOMAIN="$dominio"; guardar_config
      if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] sincronizar_cert_haproxy $dominio 1 (LE -> existente -> autofirmado)"; pausa; return; fi
      echo "Sacando certificado (se para HAProxy un momento)..."
      systemctl stop haproxy 2>/dev/null || true
      # Prioridad v3.2: Let's Encrypt -> cert existente -> autofirmado.
      # Si certbot no puede (p. ej. el dominio paso a Proxied), cae
      # al autofirmado de 10 anos y el dominio sigue funcionando.
      sincronizar_cert_haproxy "$dominio" 1
      systemctl start haproxy 2>/dev/null || true
      ;;
    2)
      [ -n "$DOMAIN" ] || { echo "No hay dominio configurado."; pausa; return; }
      if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] certbot renew --force-renewal + sincronizar_cert_haproxy"; pausa; return; fi
      certbot renew --force-renewal 2>/dev/null || echo "Certbot no pudo renovar (quizas el cert es autofirmado)."
      sincronizar_cert_haproxy "$DOMAIN" 0
      systemctl restart haproxy 2>/dev/null || true
      echo "Certificado renovado y HAProxy reiniciado."
      ;;
    3)
      echo "Dominio: ${DOMAIN:-sin configurar}"
      echo "IP VPS : $VPS_IP"
      if [ -n "$DOMAIN" ]; then echo "DNS    : $(dns_resuelve "$DOMAIN")"; fi
      if [ -f "$HAPROXY_PEM" ]; then
        echo "Cert HAProxy: $HAPROXY_PEM"
        openssl x509 -in "$HAPROXY_PEM" -noout -subject -enddate 2>/dev/null || echo "(no se pudo leer el certificado)"
      else
        echo "Cert HAProxy: no existe todavia."
      fi
      ;;
    4)
      instalar_hook_renovacion
      ;;
    0|"") return ;;
    *) echo "Opcion no valida." ;;
  esac
  pausa
}

certificado_autofirmado() {
  local dom="$1"
  mkdir -p /etc/haproxy
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] openssl req -x509 -days 3650 -nodes -subj /CN=$dom"; return 0; fi
  openssl req -x509 -newkey rsa:2048 -keyout /tmp/feerlicht-key.pem -out /tmp/feerlicht-cert.pem \
    -days 3650 -nodes -subj "/CN=$dom" 2>/dev/null
  cat /tmp/feerlicht-cert.pem /tmp/feerlicht-key.pem > "$HAPROXY_PEM"
  mkdir -p "${CERT_DIR:-/etc/haproxy}"
  cp -f "$HAPROXY_PEM" "${CERT_DIR}/$dom.pem" 2>/dev/null || true
  chmod 600 "$HAPROXY_PEM" "${CERT_DIR}/$dom.pem" 2>/dev/null || true
  rm -f /tmp/feerlicht-key.pem /tmp/feerlicht-cert.pem
  systemctl restart haproxy 2>/dev/null || true
  echo "SSL autofirmado de 10 anos listo para $dom."
}

banner_html_configurar() {
  local texto
  echo "Escribe el banner HTML (una o varias lineas). Termina con una"
  echo "linea que diga solo FIN y pulsa ENTER."
  echo "Ejemplo: <center><font color=yellow>FEERLICHT</font></center>"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] Se escribiria $BANNER_HTML y el banner SSH de texto."; pausa; return; fi
  : > /tmp/feerlicht-banner.html.tmp
  while IFS= read -r texto; do
    [ "$texto" = "FIN" ] && break
    echo "$texto" >> /tmp/feerlicht-banner.html.tmp
  done
  mv /tmp/feerlicht-banner.html.tmp "$BANNER_HTML"
  chmod 644 "$BANNER_HTML"
  # Version de texto plano para el banner SSH (sin etiquetas HTML).
  sed -e 's/<[^>]*>//g' "$BANNER_HTML" > "$BANNER_TXT" 2>/dev/null || true
  chmod 644 "$BANNER_TXT"
  grep -v '^Banner ' /etc/ssh/sshd_config > /tmp/sshd_config.tmp 2>/dev/null || true
  echo "Banner $BANNER_TXT" >> /tmp/sshd_config.tmp
  if sshd -t -f /tmp/sshd_config.tmp 2>/dev/null; then
    mv /tmp/sshd_config.tmp /etc/ssh/sshd_config
    systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
    echo "Banner HTML guardado y banner SSH actualizado."
  else
    echo "ERROR: sshd -t fallo. No se toco sshd_config."
  fi
  pausa
}

menu_dominio() {
  local op
  while true; do
    clear
    echo "=============================================================="
    echo "  DOMINIO Y BANNER (v3 simple, solo Termius)"
    echo "=============================================================="
    echo "  Dominio actual: ${DOMAIN:-sin configurar}"
    echo "=============================================================="
    echo "  [1] Gestor de Dominio y Certificado SSL"
    echo "  [2] Configurar Banner HTML"
    echo "  [3] Bot de Telegram (no incluido en v3)"
    echo "  [4] Panel Web (no incluido en v3)"
    echo "  [0] Volver"
    echo "=============================================================="
    read -r -p "Selecciona una opcion: " op
    case "$op" in
      1) dominio_configurar ;;
      2) banner_html_configurar ;;
      3) echo "Bot de Telegram no incluido en v3 (simple, solo Termius)."; pausa ;;
      4) echo "Panel Web no incluido en v3 (simple, solo Termius)."; pausa ;;
      0|"") return ;;
      *) echo "Opcion no valida."; pausa ;;
    esac
  done
}

# --- Sistema y Seguridad ------------------------------------------------------

# --- Nombres estilo Golbert (wrappers, codigo propio) -------------------------
guardar_dominio() {
  # guardar_dominio <dominio>: valida y guarda en config.
  if dominio_valido "${1:-}"; then DOMAIN="$1"; guardar_config; echo "Dominio guardado: $DOMAIN"; else echo "Dominio no valido."; return 1; fi
}
obtener_dominio_actual() { echo "${DOMAIN:-}"; }
obtener_dominio_guardado() { echo "${DOMAIN:-}"; }
obtener_dominio_cn() {
  if [ -f "$HAPROXY_PEM" ]; then openssl x509 -in "$HAPROXY_PEM" -noout -subject 2>/dev/null | sed 's/.*CN *= *//'; else echo "${DOMAIN:-sin cert}"; fi
}
verificar_cloudflare_ip() { es_ip_cloudflare "${1:-}"; }
distribuir_certificado() { sincronizar_cert_haproxy "${1:-$DOMAIN}"; }
generar_o_vincular_cert() { certificado_haproxy "${1:-$DOMAIN}"; }
tramitar_ssl() { certificado_haproxy "${1:-$DOMAIN}"; }
renovar_ssl_dominio() {
  [ -n "$DOMAIN" ] || { echo "No hay dominio configurado."; return 1; }
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] certbot renew --force-renewal"; return 0; fi
  certbot renew --force-renewal 2>/dev/null || echo "Certbot no pudo renovar (quizas el cert es autofirmado)."
  sincronizar_cert_haproxy "$DOMAIN"
}
ver_estado_cert() {
  echo "Dominio: ${DOMAIN:-sin configurar}  IP VPS: $VPS_IP"
  [ -n "$DOMAIN" ] && echo "DNS    : $(dns_resuelve "$DOMAIN")"
  if [ -f "$HAPROXY_PEM" ]; then openssl x509 -in "$HAPROXY_PEM" -noout -subject -enddate 2>/dev/null || echo "(no se pudo leer el certificado)"; else echo "Cert HAProxy: no existe todavia."; fi
}
instalar_hook_renovacion() {
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] Crear hook 99-feerlicht-haproxy.sh"; return 0; fi
  mkdir -p /etc/letsencrypt/renewal-hooks/deploy
  cat > /etc/letsencrypt/renewal-hooks/deploy/99-feerlicht-haproxy.sh <<HOOKEOF
#!/bin/bash
DOM="$DOMAIN"
if [ -s "/etc/letsencrypt/live/\${DOM}/fullchain.pem" ] && [ -s "/etc/letsencrypt/live/\${DOM}/privkey.pem" ]; then
    cat "/etc/letsencrypt/live/\${DOM}/fullchain.pem" "/etc/letsencrypt/live/\${DOM}/privkey.pem" > "${CERT_DIR}/\${DOM}.pem"
    cp -f "${CERT_DIR}/\${DOM}.pem" "$HAPROXY_PEM" 2>/dev/null || true
    chmod 600 "${CERT_DIR}/\${DOM}.pem" "$HAPROXY_PEM" 2>/dev/null || true
    systemctl reload haproxy 2>/dev/null || systemctl restart haproxy 2>/dev/null
fi
HOOKEOF
  chmod +x /etc/letsencrypt/renewal-hooks/deploy/99-feerlicht-haproxy.sh
  echo "Hook de auto-renovacion activado: 99-feerlicht-haproxy.sh"
}
