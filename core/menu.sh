# LICHT PANEL v3.2 - core/menu.sh
# Menu principal (LICHT PANEL, estilo Golbert v2.3 / FEERLICHT v2, simple Termius).


menu_principal() {
  local op
  while true; do
    cabecera
    echo "  [1] GESTION DE CUENTAS SSH / VPN"
    echo "  [2] ADMINISTRACION SSH (Usuarios, Limite, HWID)"
    echo "  [3] ADMINISTRACION XRAY / V2RAY (VMess, VLESS, Trojan)"
    echo "  [4] INSTALADORES Y GESTOR DE PROTOCOLOS (Motor HAProxy+Xray+SSH-WS)"
    echo "  [5] SISTEMA Y SEGURIDAD (Firewall, Puertos, Specs, Speedtest)"
    echo "  [6] DOMINIO Y BANNER (sin bot ni panel web)"
    echo "  [7] AJUSTES DEL PANEL (Actualizar, Root, Idioma)"
    echo "  [88] DESINSTALAR SCRIPT"
    echo "  [0] SALIR"
    echo "=============================================================="
    read -r -p "Selecciona una opcion: " op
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
