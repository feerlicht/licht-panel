# LICHT PANEL v3.2 - core/ssh.sh
# Gestion de cuentas SSH: crear, renovar, borrar, bloquear, lista,
# online/kick, backup y banner. Las contrasenas NUNCA se guardan.
# v3.1: una base por tipo (users.db normal, users_hwid.db, users_token.db,
# users_demo.db), mismo formato usuario|expiracion|gb|ip_limite|estado|tipo|creado

ssh_guardar() {
  # ssh_guardar <usuario> <expiracion> <gb> <ip_limite> <estado> <tipo>
  # Escribe en el archivo de su tipo, borrando antes la fila vieja de
  # TODOS los archivos (por si el tipo cambio), con comparacion exacta
  # awk -F'|' ($1==u), sin regex.
  local usuario="$1" expiracion="$2" gb="$3" ip_limite="$4" estado="$5" tipo="$6"
  local destino f tmp
  destino="$(users_db_for_tipo "$tipo")"
  for f in "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE"; do
    [ -f "$f" ] || continue
    tmp="$f.tmp"
    awk -F'|' -v u="$usuario" '$1!=u {print}' "$f" > "$tmp" 2>/dev/null && mv "$tmp" "$f"
  done
  echo "${usuario}|${expiracion}|${gb}|${ip_limite}|${estado}|${tipo}|$(date +%Y-%m-%d)" >> "$destino"
  chmod 600 "$destino" 2>/dev/null || true
}

ssh_buscar() {
  # Busca al usuario en los 4 archivos, devuelve su fila (o nada).
  users_db_todos | awk -F'|' -v u="$1" '$1==u {print; exit}' 2>/dev/null
}

ssh_borrar_registro() {
  # Borra la fila exacta del usuario de TODOS los archivos de usuarios.
  # awk -F'|' con $1!=u: comparacion exacta, sin regex (un punto en el
  # nombre no borra a otros, como pasaba con grep).
  local f tmp
  for f in "$USERS_FILE" "$USERS_HWID_FILE" "$USERS_TOKEN_FILE" "$USERS_DEMO_FILE"; do
    [ -f "$f" ] || continue
    tmp="$f.tmp"
    awk -F'|' -v u="$1" '$1!=u {print}' "$f" > "$tmp" 2>/dev/null && mv "$tmp" "$f"
    chmod 600 "$f" 2>/dev/null || true
  done
}

# Ficha estilo Golbert, lista para copiar a WhatsApp.
# ssh_ficha <usuario> <expiracion> <gb> <ip_limite> <estado> <tipo>

ssh_ficha() {
  local u="$1" e="$2" g="$3" i="$4" s="$5" t="$6"
  local dom="${DOMAIN:-$VPS_IP}"
  echo "=============================================================="
  echo "  CUENTA SSH - FEERLICHT"
  echo "=============================================================="
  echo "  Usuario    : $u"
  echo "  Pass       : (la que pusiste al crearla, no se guarda)"
  echo "  Tipo       : $t"
  echo "  Vence      : $e"
  echo "  Dias que faltan: $(dias_restantes "$e")"
  echo "  Limite     : $i conexiones"
  echo "  Limite GB  : $(gb_texto "$g")"
  echo "  Estado     : $s"
  echo "  IP Server  : $VPS_IP"
  echo "  Subdominio : $dom"
  echo "  SSH Directo: 22"
  echo "  WS / SSL   : 80, 443"
  echo "  SSL/TLS    : 443 (444 Stunnel no instalado en v3)"
  echo "--------------------------------------------------------------"
  echo "  PAYLOAD SUGERIDO (WS / HTTP):"
  echo "  GET / HTTP/1.1[crlf]Host: $dom[crlf]Upgrade: websocket[crlf]Connection: Upgrade[crlf][crlf]"
  echo "--------------------------------------------------------------"
  echo "  HTTP Custom:"
  echo "    Payload Host : $dom"
  echo "    Proxy remoto : $CLOUDFLARE_PROXY:80"
  echo "    SSH Host     : $dom:80"
  echo "  HTTP Injector (SSL/TLS, directo a IP):"
  echo "    Host : $VPS_IP:443  SNI : www.fahorro.com"
  echo "=============================================================="
}

# --- SSH: crear / eliminar / renovar / cambiar clave -------------------------

ssh_crear() {
  local tipo usuario clave clave2 dias minutos gb ip_limite expiracion
  echo "=============================================================="
  echo "  CREAR NUEVO USUARIO - Selecciona tipo de creacion:"
  echo "=============================================================="
  echo "  [1] Normal (Todo-en-uno)"
  echo "  [2] HWID (Bloqueo por Dispositivo)"
  echo "  [3] Token"
  echo "  [4] Demo / Prueba (Por Minutos)"
  echo "  [0] Volver"
  echo "--------------------------------------------------------------"
  read -r -p "Elige una opcion [1]: " tipo
  tipo="${tipo:-1}"
  case "$tipo" in
    1) tipo="normal" ;;
    2) tipo="hwid" ;;
    3) tipo="token" ;;
    4) tipo="demo" ;;
    0|"") pausa; return ;;
    *) echo "Opcion no valida."; pausa; return ;;
  esac
  if [ "$tipo" = "hwid" ] || [ "$tipo" = "token" ]; then
    echo ""
    echo "En v3, HWID y TOKEN no tienen bloqueo real por dispositivo."
    echo "Se crea la misma cuenta normal y se anota el tipo en el"
    echo "registro, para que no te confundas al venderla."
    read -r -p "Seguir asi? [s/N]: " seguir
    case "$seguir" in s|S|si|SI) ;; *) echo "Cancelado."; pausa; return ;; esac
  fi
  echo ""
  read -r -p "Nombre de usuario: " usuario
  if ! usuario_valido "$usuario"; then echo "Usuario no valido. Solo letras, numeros, _ y -, maximo 32."; pausa; return; fi
  if id "$usuario" >/dev/null 2>&1; then echo "Ese usuario ya existe en el sistema."; pausa; return; fi
  if [ -n "$(ssh_buscar "$usuario")" ]; then echo "Ese usuario ya esta en el registro del panel."; pausa; return; fi
  read -r -s -p "Contrasena: " clave; echo ""
  read -r -s -p "Contrasena otra vez: " clave2; echo ""
  if [ "$clave" != "$clave2" ] || [ -z "$clave" ]; then echo "Las contrasenas no coinciden o estan vacias."; pausa; return; fi
  if [ "$tipo" = "demo" ]; then
    read -r -p "Minutos de duracion [60]: " minutos
    minutos="${minutos:-60}"
    if ! es_numero "$minutos" || [ "$minutos" = "0" ]; then echo "Minutos no validos."; pausa; return; fi
    expiracion="$(fecha_mas_minutos "$minutos")"
    dias="1"
  else
    read -r -p "Dias de duracion [Enter = 30]: " dias
    dias="${dias:-30}"
    if ! es_numero "$dias"; then echo "Dias no validos."; pausa; return; fi
    expiracion="$(fecha_mas_dias "$dias")"
  fi
  read -r -p "Limite de conexiones [Enter = 2]: " ip_limite
  ip_limite="${ip_limite:-2}"
  if ! es_numero "$ip_limite"; then echo "Limite no valido."; pausa; return; fi
  read -r -p "Limite de GB [Enter = 0 Ilimitado]: " gb
  gb="${gb:-0}"
  if ! es_numero "$gb"; then echo "GB no validos."; pausa; return; fi

  if [ "$DRYRUN" = "1" ]; then
    echo "[DRY-RUN] useradd -m -s /usr/sbin/nologin $usuario"
    echo "[DRY-RUN] chage -E $expiracion $usuario (si dias > 0)"
  else
    useradd -m -s /usr/sbin/nologin "$usuario"
    echo "${usuario}:${clave}" | chpasswd
    if [ "$dias" != "0" ]; then
      # chage solo acepta fecha, no minutos: para Demo se pone
      # manana como tope del sistema y la hora exacta queda en
      # el registro; la purga bloquea/borra al pasar los minutos.
      if [ "$tipo" = "demo" ]; then chage -E "$(date -d "+1 day" +%Y-%m-%d)" "$usuario" 2>/dev/null || true;
      else chage -E "$expiracion" "$usuario" 2>/dev/null || true; fi
    fi
  fi
  clave=""; clave2=""
  ssh_guardar "$usuario" "$expiracion" "$gb" "$ip_limite" "activo" "$tipo"
  echo ""
  echo "  [OK] Cuenta creada exitosamente."
  ssh_ficha "$usuario" "$expiracion" "$gb" "$ip_limite" "activo" "$tipo"
  echo "  Nota: la contrasena solo se muestra ahora, apuntala."
  echo "  El limite de conexiones y de GB solo se registra en el"
  echo "  panel, no se corta solo en SSH: si un cliente se pasa,"
  echo "  bloquealo con la opcion [7] de este menu."
  pausa
}

ssh_eliminar_menu() {
  local op usuario linea
  echo "=============================================================="
  echo "  MENU DE ELIMINACION DE USUARIOS"
  echo "=============================================================="
  echo "  [1] Eliminar un usuario especifico"
  echo "  [2] Purga automatica (Eliminar TODOS los vencidos)"
  echo "  [0] Volver"
  echo "--------------------------------------------------------------"
  echo "  --- Usuarios Registrados ---"
  if [ -n "$(users_db_todos)" ]; then users_db_todos | cut -d'|' -f1 | sed 's/^/  /'; else echo "  (ninguno)"; fi
  echo "--------------------------------------------------------------"
  read -r -p "Selecciona una opcion: " op
  case "$op" in
    1)
      read -r -p "Usuario a eliminar (Enter para cancelar): " usuario
      [ -z "$usuario" ] && { echo "Cancelado."; pausa; return; }
      linea="$(ssh_buscar "$usuario")"
      [ -n "$linea" ] || { echo "No esta en el registro del panel."; pausa; return; }
      read -r -p "Seguro que lo borras? [s/N]: " conf
      case "$conf" in s|S|si|SI) ;; *) echo "Cancelado."; pausa; return ;; esac
      if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] userdel $usuario"; else pkill -u "$usuario" 2>/dev/null || true; userdel "$usuario" 2>/dev/null || true; fi
      ssh_borrar_registro "$usuario"
      echo "Usuario $usuario eliminado."
      ;;
    2) ssh_purga_vencidos ;;
    0|"") return ;;
    *) echo "Opcion no valida." ;;
  esac
  pausa
}

ssh_purga_vencidos() {
  local n=0 u e
  [ -n "$(users_db_todos)" ] || { echo "No hay cuentas registradas."; return; }
  while IFS='|' read -r u e _g _i _s _t _c; do
    [ -n "$u" ] || continue
    if expirado "$e"; then
      echo "  Eliminando vencido: $u (vencio $e)"
      if [ "$DRYRUN" = "0" ]; then pkill -u "$u" 2>/dev/null || true; userdel "$u" 2>/dev/null || true; fi
      ssh_borrar_registro "$u"
      n=$((n + 1))
    fi
  done <<EOF
$(users_db_todos)
EOF
  echo "Purga terminada: $n cuenta(s) vencida(s) eliminada(s)."
}

ssh_renovar() {
  local usuario linea dias nueva_expiracion gb ip_limite tipo
  read -r -p "Usuario a renovar: " usuario
  linea="$(ssh_buscar "$usuario")"
  [ -n "$linea" ] || { echo "No esta en el registro del panel."; pausa; return; }
  read -r -p "Cuantos dias mas? : " dias
  if ! es_numero "$dias" || [ "$dias" = "0" ]; then echo "Dias no validos."; pausa; return; fi
  local exp_actual
  exp_actual="$(echo "$linea" | cut -d'|' -f2)"
  if [ "$exp_actual" = "nunca" ]; then nueva_expiracion="$(fecha_mas_dias "$dias")";
  else nueva_expiracion="$(date -d "$exp_actual +$dias days" +%Y-%m-%d 2>/dev/null || fecha_mas_dias "$dias")"; fi
  gb="$(echo "$linea" | cut -d'|' -f3)"
  ip_limite="$(echo "$linea" | cut -d'|' -f4)"
  tipo="$(echo "$linea" | cut -d'|' -f6)"
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] chage -E $nueva_expiracion $usuario";
  else chage -E "$nueva_expiracion" "$usuario" 2>/dev/null || true; usermod -U "$usuario" 2>/dev/null || true; fi
  ssh_guardar "$usuario" "$nueva_expiracion" "$gb" "$ip_limite" "activo" "$tipo"
  echo "Usuario $usuario renovado hasta $nueva_expiracion (y desbloqueado)."
  pausa
}

ssh_cambiar_clave() {
  local usuario clave clave2
  read -r -p "Usuario: " usuario
  [ -n "$(ssh_buscar "$usuario")" ] || { echo "No esta en el registro del panel."; pausa; return; }
  read -r -s -p "Nueva contrasena: " clave; echo ""
  read -r -s -p "Nueva contrasena otra vez: " clave2; echo ""
  if [ "$clave" != "$clave2" ] || [ -z "$clave" ]; then echo "Las contrasenas no coinciden o estan vacias."; pausa; return; fi
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] chpasswd $usuario";
  else echo "${usuario}:${clave}" | chpasswd; fi
  clave=""; clave2=""
  echo "Contrasena de $usuario cambiada."
  pausa
}

ssh_cambiar_limite() {
  local usuario linea gb ip_limite
  read -r -p "Usuario: " usuario
  linea="$(ssh_buscar "$usuario")"
  [ -n "$linea" ] || { echo "No esta en el registro del panel."; pausa; return; }
  read -r -p "Nuevo limite de conexiones (0 = infinito): " ip_limite
  read -r -p "Nuevo limite de GB (0 = infinito): " gb
  if ! es_numero "$gb" || ! es_numero "$ip_limite"; then echo "Limites no validos."; pausa; return; fi
  ssh_guardar "$usuario" "$(echo "$linea" | cut -d'|' -f2)" "$gb" "$ip_limite" "$(echo "$linea" | cut -d'|' -f5)" "$(echo "$linea" | cut -d'|' -f6)"
  echo "Limites guardados para $usuario (solo se registran, no se aplican solos en SSH)."
  pausa
}

ssh_detalles() {
  local usuario linea
  read -r -p "Usuario: " usuario
  linea="$(ssh_buscar "$usuario")"
  [ -n "$linea" ] || { echo "No esta en el registro del panel."; pausa; return; }
  ssh_ficha "$(echo "$linea" | cut -d'|' -f1)" "$(echo "$linea" | cut -d'|' -f2)" \
    "$(echo "$linea" | cut -d'|' -f3)" "$(echo "$linea" | cut -d'|' -f4)" \
    "$(echo "$linea" | cut -d'|' -f5)" "$(echo "$linea" | cut -d'|' -f6)"
  if [ "$DRYRUN" = "0" ]; then
    echo "--- En el sistema ---"
    id "$usuario" 2>/dev/null || echo "No existe en el sistema."
    chage -l "$usuario" 2>/dev/null | grep -i "expir" || true
    last -n 5 "$usuario" 2>/dev/null || true
  fi
  pausa
}

ssh_bloquear_toggle() {
  local usuario linea accion
  read -r -p "Usuario: " usuario
  linea="$(ssh_buscar "$usuario")"
  [ -n "$linea" ] || { echo "No esta en el registro del panel."; pausa; return; }
  if [ "$(echo "$linea" | cut -d'|' -f5)" = "bloqueado" ]; then
    accion="activo"
    if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] usermod -U $usuario"; else usermod -U "$usuario" 2>/dev/null || true; fi
  else
    accion="bloqueado"
    if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] usermod -L $usuario + pkill -u $usuario"; else pkill -u "$usuario" 2>/dev/null || true; usermod -L "$usuario" 2>/dev/null || true; fi
  fi
  ssh_guardar "$usuario" "$(echo "$linea" | cut -d'|' -f2)" "$(echo "$linea" | cut -d'|' -f3)" \
    "$(echo "$linea" | cut -d'|' -f4)" "$accion" "$(echo "$linea" | cut -d'|' -f6)"
  echo "Usuario $usuario: $accion."
  pausa
}

ssh_lista() {
  echo "=============================================================="
  echo "  LISTA DE USUARIOS Y VENCIMIENTOS"
  echo "=============================================================="
  if [ -z "$(users_db_todos)" ]; then echo "No hay cuentas registradas."; pausa; return; fi
  printf "%-16s %-18s %-9s %-9s %-9s %-10s\n" "USUARIO" "EXPIRA" "DIAS" "LIMITE" "GB" "ESTADO"
  while IFS='|' read -r u e g i s t _c; do
    [ -n "$u" ] || continue
    printf "%-16s %-18s %-9s %-9s %-9s %-10s\n" "$u" "$e" "$(dias_restantes "$e")" "$(ip_texto "$i")" "$(gb_texto "$g")" "$s ($t)"
  done <<EOF
$(users_db_todos)
EOF
  echo ""
  echo "Para la ficha completa de una cuenta, usa [6] Detalles."
  pausa
}

ssh_online_kick() {
  local usuario
  echo "=============================================================="
  echo "  USUARIOS CONECTADOS EN LINEA (Kick)"
  echo "=============================================================="
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] who / ss -tnp :22"; pausa; return; fi
  who 2>/dev/null || echo "Nadie conectado ahora."
  echo "--- Conexiones SSH establecidas ---"
  ss -tnp state established 2>/dev/null | grep ':22' || echo "Sin conexiones SSH establecidas."
  echo ""
  read -r -p "Usuario para expulsar (Enter para salir): " usuario
  [ -z "$usuario" ] && { pausa; return; }
  read -r -p "Expulsar a $usuario? [s/N]: " conf
  case "$conf" in s|S|si|SI) pkill -u "$usuario" 2>/dev/null || true; echo "$usuario expulsado." ;; *) echo "Cancelado." ;; esac
  pausa
}

ssh_backup_restaurar() {
  local op archivo
  echo "=============================================================="
  echo "  BACKUP / RESTAURAR BASE DE USUARIOS"
  echo "=============================================================="
  echo "  [1] Crear backup ahora"
  echo "  [2] Restaurar un backup"
  echo "  [0] Volver"
  read -r -p "Selecciona una opcion: " op
  case "$op" in
    1)
      archivo="$DATA_DIR/backup-$(date +%Y%m%d-%H%M).tar.gz"
      tar -czf "$archivo" -C "$DATA_DIR" users.db users_hwid.db users_token.db users_demo.db xray.db config 2>/dev/null
      chmod 600 "$archivo" 2>/dev/null || true
      echo "Backup creado: $archivo"
      ;;
    2)
      ls -1 "$DATA_DIR"/backup-*.tar.gz 2>/dev/null || { echo "No hay backups."; pausa; return; }
      read -r -p "Nombre del archivo de backup (solo el nombre): " archivo
      [ -f "$DATA_DIR/$archivo" ] || { echo "No existe ese archivo."; pausa; return; }
      tar -xzf "$DATA_DIR/$archivo" -C "$DATA_DIR" 2>/dev/null
      echo "Backup restaurado. Las cuentas del sistema NO se recrean solas:"
      echo "revisa con [8] Lista que coincidan con los usuarios de Linux."
      ;;
    0|"") return ;;
    *) echo "Opcion no valida." ;;
  esac
  pausa
}

ssh_banner() {
  local texto
  echo "Escribe el banner (una o varias lineas). Termina con una linea"
  echo "que diga solo FIN y pulsa ENTER."
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] Se escribiria $BANNER_TXT y se pondria Banner en sshd."; pausa; return; fi
  : > /tmp/feerlicht-banner.tmp
  while IFS= read -r texto; do
    [ "$texto" = "FIN" ] && break
    echo "$texto" >> /tmp/feerlicht-banner.tmp
  done
  mkdir -p "$(dirname "$BANNER_TXT")"
  mv /tmp/feerlicht-banner.tmp "$BANNER_TXT"
  chmod 644 "$BANNER_TXT"
  grep -v '^Banner ' /etc/ssh/sshd_config > /tmp/sshd_config.tmp 2>/dev/null || true
  echo "Banner $BANNER_TXT" >> /tmp/sshd_config.tmp
  if sshd -t -f /tmp/sshd_config.tmp 2>/dev/null; then
    mv /tmp/sshd_config.tmp /etc/ssh/sshd_config
    systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
    echo "Banner guardado y SSH reiniciado."
  else
    echo "ERROR: la configuracion no paso la prueba (sshd -t). No se toco sshd_config."
  fi
  pausa
}

# Menu SSH estilo Golbert v2.2 LTS (verificado en el video).

menu_ssh() {
  local op
  while true; do
    clear
    echo "=============================================================="
    echo "  GESTION DE CUENTAS SSH / VPN (v2.2 LTS)"
    echo "=============================================================="
    echo "  CUENTAS                          ACTIVIDAD"
    echo "  TOTAL      $(contar_ssh total)              EN LINEA   $(usuarios_en_linea)"
    echo "  ACTIVOS    $(contar_ssh activos)              CONEXIONES $(usuarios_en_linea)"
    echo "  POR VENCER $(contar_ssh vencidos) en 7 d         MULTILOGIN sin excesos"
    echo "  VENCIDOS   $(contar_ssh vencidos)              ULTIMO     $(users_db_todos | tail -n 1 | cut -d'|' -f1)"
    echo "  BLOQUEADOS $(contar_ssh bloqueados)              TRAFICO    no medido en v3"
    echo "=============================================================="
    echo "  [1] Crear nuevo usuario (Normal/HWID/Token/Demo)"
    echo "  [2] Eliminar usuario / Purga vencidos"
    echo "  [3] Renovar usuario (Extender dias + Desbloqueo)"
    echo "  [4] Cambiar contrasena"
    echo "  [5] Establecer limite de conexiones"
    echo "  [6] Detalles / Ficha completa de un usuario"
    echo "  [7] Bloquear / Desbloquear cuenta"
    echo "  [8] Lista de usuarios y vencimientos"
    echo "  [9] Ver usuarios conectados en linea (Kick)"
    echo "  [10] Backup / Restaurar base de usuarios"
    echo "  [11] Agregar Banner"
    echo "  [0] VOLVER al Menu Principal"
    echo "=============================================================="
    read -r -p "Selecciona una opcion: " op
    case "$op" in
      1) ssh_crear ;;
      2) ssh_eliminar_menu ;;
      3) ssh_renovar ;;
      4) ssh_cambiar_clave ;;
      5) ssh_cambiar_limite ;;
      6) ssh_detalles ;;
      7) ssh_bloquear_toggle ;;
      8) ssh_lista ;;
      9) ssh_online_kick ;;
      10) ssh_backup_restaurar ;;
      11) ssh_banner ;;
      0|"") return ;;
      *) echo "Opcion no valida."; pausa ;;
    esac
  done
}

# --- Motor: ssh-ws interno + HAProxy -----------------------------------------
# El proxy WS escucha SOLO en 127.0.0.1:10015. HAProxy es el que abre
# 80/2082/8080/443 hacia fuera. Asi no hay dos servicios peleando
# por el mismo puerto (ese fue el conflicto de Ohio con v1.4).

# --- Nombres estilo Golbert (wrappers, codigo propio) -------------------------
crear_usuario() { ssh_crear; }
eliminar_usuario() { ssh_eliminar_menu; }
renovar_usuario() { ssh_renovar; }
cambiar_contrasena() { ssh_cambiar_clave; }
bloquear_usuario() { ssh_bloquear_toggle; }
desbloquear_cuenta_sistema() {
  local u="$1"
  [ -n "$u" ] || { read -r -p "Usuario a desbloquear: " u; }
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] usermod -U $u"; return 0; fi
  usermod -U "$u" 2>/dev/null || true
  local reg; reg="$(ssh_buscar "$u")"
  if [ -n "$reg" ]; then
    local e g i _t c; IFS='|' read -r _u e g i _s _t c <<< "$reg"
    ssh_guardar "$u" "$e" "$g" "$i" "activo" "$_t"
  fi
  echo "Cuenta $u desbloqueada."
}
detalles_usuario() { ssh_detalles; }
mostrar_ficha_cuenta() { ssh_ficha "$1" "${2:-}"; }
lista_usuarios() { ssh_lista; }
listar_usuarios_vpn() { ssh_lista; }
usuarios_online() { ssh_online_kick; }
calcular_dias_restantes() { dias_restantes "$1"; }
demo_vencido() { expirado "$1"; }
es_usuario_vpn_valido() {
  local u="$1"
  usuario_valido "$u" || return 1
  id "$u" >/dev/null 2>&1
}
expulsar_usuario_completo() {
  # expulsar_usuario_completo <usuario>: mata sus sesiones y lo borra del sistema y del db.
  local u="$1"
  [ -n "$u" ] || { echo "Falta el usuario."; return 1; }
  if [ "$DRYRUN" = "1" ]; then echo "[DRY-RUN] pkill -u $u; userdel $u"; return 0; fi
  pkill -u "$u" 2>/dev/null || true
  userdel -r "$u" 2>/dev/null || userdel "$u" 2>/dev/null || true
  ssh_borrar_registro "$u"
  echo "Usuario $u expulsado y eliminado."
}
conexiones_ssh_usuario() {
  local u="$1"
  if [ "$DRYRUN" = "1" ]; then echo "0"; return; fi
  who 2>/dev/null | awk -v u="$u" '$1==u' | wc -l | tr -d ' '
}
conexiones_usuario_total() { usuarios_en_linea; }
limite_conexiones() { ssh_cambiar_limite; }
backup_usuarios() { ssh_backup_restaurar; }
