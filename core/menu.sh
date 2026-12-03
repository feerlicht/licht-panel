# LICHT PANEL v3.4 - core/menu.sh
# Menu principal (LICHT PANEL, estilo Golbert v2.3 / FEERLICHT v2, simple Termius).


menu_principal() {
  local op
  while true; do
    cabecera
    printf '%s  [1] %s%s%s\n' "$NEON_CYAN" "$NEON_BOLD" "GESTION DE CUENTAS SSH / VPN" "$NEON_RESET"
    printf '%s  [2] %s%s%s\n' "$NEON_MAGENTA" "$NEON_BOLD" "ADMINISTRACION SSH (Usuarios, Limite, HWID)" "$NEON_RESET"
    printf '%s  [3] %s%s%s\n' "$NEON_YELLOW" "$NEON_BOLD" "ADMINISTRACION XRAY / V2RAY (VMess, VLESS, Trojan)" "$NEON_RESET"
    printf '%s  [4] %s%s%s\n' "$NEON_GREEN" "$NEON_BOLD" "INSTALADORES Y GESTOR DE PROTOCOLOS (Motor HAProxy+Xray+SSH-WS)" "$NEON_RESET"
    printf '%s  [5] %s%s%s\n' "$NEON_BLUE" "$NEON_BOLD" "SISTEMA Y SEGURIDAD (Firewall, Puertos, Specs, Speedtest)" "$NEON_RESET"
    printf '%s  [6] %s%s%s\n' "$NEON_CYAN" "$NEON_BOLD" "DOMINIO Y BANNER (sin bot ni panel web)" "$NEON_RESET"
    printf '%s  [7] %s%s%s\n' "$NEON_MAGENTA" "$NEON_BOLD" "AJUSTES DEL PANEL (Actualizar, Root, Idioma)" "$NEON_RESET"
    printf '%s  [88] %s%s%s\n' "$NEON_RED" "$NEON_BOLD" "DESINSTALAR SCRIPT" "$NEON_RESET"
    printf '%s  [0] %s%s%s\n' "$NEON_YELLOW" "$NEON_BOLD" "SALIR" "$NEON_RESET"
    linea_neon "$NEON_RED"
    printf '%s  VERSION SCRIPT: LICHT PANEL v3.4%s\n' "$NEON_RED$NEON_BOLD" "$NEON_RESET"
    linea_neon "$NEON_RED"
    linea_neon "$NEON_MAGENTA"
    printf '%sSelecciona una opcion: %s' "$NEON_BOLD$NEON_YELLOW" "$NEON_RESET"
    read -r op
    case "$op" in
      1) menu_ssh ;;
      2) menu_ssh ;;
      3) menu_xray ;;
      4) menu_motor ;;
      5) menu_sistema ;;
      6) menu_dominio ;;
      7) menu_ajustes ;;
      88) desinstalar ;;
      0|x|X|"") echo "Saliendo del panel. Para volver: feerlicht"; exit 0 ;;
      *) echo "Opcion no valida."; pausa ;;
    esac
  done
}

# --- Inicio --------------------------------------------------------------------

# --- Nombres estilo Golbert (wrappers, codigo propio) -------------------------
mostrar_resumen_estado() {
  echo "IP: ${VPS_IP:-sin detectar}  Dominio: ${DOMAIN:-sin configurar}"
  echo "SSH: $(contar_ssh total) creados, $(contar_ssh activos) activos, $(contar_ssh vencidos) vencidos, $(contar_ssh bloqueados) bloqueados"
  echo "VMess: $(contar_xray vmess)  VLESS: $(contar_xray vless)  Trojan: $(contar_xray trojan)"
  echo "SSH $(servicio_estado ssh)  HAPROXY $(servicio_estado haproxy)  XRAY $(servicio_estado feerlicht-xray-vmess)  SSH-WS $(servicio_estado "ssh-ws")"
}
mostrar_metodos_activos() {
  echo "Metodos activos en v3:"
  echo "  - SSH directo: puerto 22"
  echo "  - SSH + WebSocket (HTTP Custom): puertos 80, 2082, 8080"
  echo "  - SSH + SSL/TLS (OxxoCel): puerto 443, SNI"
  echo "  - VMess/VLESS/Trojan por Xray: solo si el motor Xray esta ON"
}
