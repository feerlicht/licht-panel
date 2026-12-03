#!/usr/bin/env bash
# ============================================================================
#  FEERLICHT v3.6 - install.sh
#  Instala el panel modular en el Droplet de DigitalOcean (Ubuntu 24.04,
#  como root). Copia panel.sh + core/ a /etc/feerlicht-panel-v3/ y crea
#  el comando `feerlicht` en /usr/local/bin.
#
#  Uso (como root, en Termius, dentro de la carpeta subida por SFTP):
#    bash install.sh
#    feerlicht
#
#  No pide licencia, no descarga nada de internet, no toca cuentas
#  SSH existentes. Si el panel ya estaba instalado, se conserva
#  /etc/feerlicht-panel-v3/config, users.db, users_hwid.db,
#  users_token.db, users_demo.db y xray.db (no se borran).
#  Migracion v3.1: si un users.db viejo (todo en uno) trae filas
#  hwid/token/demo, se mueven a su archivo; ver migrar_db_usuarios.
# ============================================================================
set -u
SRC_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd)"
DEST_DIR="/etc/feerlicht-panel-v3"

if [ "$(id -u)" != "0" ]; then
  echo "Corre este instalador como root (en DigitalOcean el usuario es root)."
  exit 1
fi

if [ ! -f "$SRC_DIR/panel.sh" ] || [ ! -d "$SRC_DIR/core" ]; then
  echo "ERROR: no se encontraron panel.sh y core/ en $SRC_DIR."
  echo "Sube TODA la carpeta feerlicht-panel-v3 por SFTP, no solo un archivo."
  exit 1
fi

echo "Instalando LICHT PANEL (FEERLICHT v3.6) en $DEST_DIR ..."
mkdir -p "$DEST_DIR"
# Conservar datos si ya existia una instalacion anterior.
for _f in config users.db users_hwid.db users_token.db users_demo.db xray.db banner.html; do
  if [ -f "$DEST_DIR/$_f" ]; then
    cp "$DEST_DIR/$_f" "/tmp/feerlicht-v3-$_f.bak" 2>/dev/null || true
  fi
done

cp "$SRC_DIR/panel.sh" "$DEST_DIR/panel.sh"
# Copiar el CONTENIDO de core/, no la carpeta en si: si /etc/.../core ya existe,
# "cp -r core core" crearia core/core/ y dejaria los archivos viejos en su lugar.
mkdir -p "$DEST_DIR/core"
cp -r "$SRC_DIR/core/." "$DEST_DIR/core/"
rm -rf "$DEST_DIR/core/core" 2>/dev/null || true
chmod 755 "$DEST_DIR/panel.sh" "$DEST_DIR/core"/*.sh
chmod 644 "$DEST_DIR/core/ws_proxy.py"

# v3.6: binario ssh-ws integrado en el panel (carpeta bin/).
# Si la carpeta trae bin/ssh-ws (el binario de Lupita), se instala
# en /usr/bin/ssh-ws y tambien en /usr/bin/ssh-ws-pro (mismo binario;
# el -pro escucha en el 2082). Asi una VPS nueva ya trae el binario
# sin depender de que el VPS de Lupita siga existiendo.
# Si no hay bin/ssh-ws, se avisa y se sigue con el proxy Python.
BIN_MD5_ESPERADO="69a9e0115ea117bd0d77aa4a3f84367c"
if [ -f "$SRC_DIR/bin/ssh-ws" ]; then
  _tam_bin=$(stat -c%s "$SRC_DIR/bin/ssh-ws" 2>/dev/null || echo 0)
  if [ "$_tam_bin" -gt 1000000 ]; then
    if command -v md5sum >/dev/null 2>&1; then
      _md5_bin=$(md5sum "$SRC_DIR/bin/ssh-ws" | awk '{print $1}')
      if [ "$_md5_bin" != "$BIN_MD5_ESPERADO" ]; then
        echo "[AVISO] bin/ssh-ws tiene md5 $_md5_bin, distinto al esperado $BIN_MD5_ESPERADO."
        echo "        Se instala igual por tamano, pero revisa que sea el binario de Lupita."
      fi
    fi
    cp "$SRC_DIR/bin/ssh-ws" /usr/bin/ssh-ws
    cp "$SRC_DIR/bin/ssh-ws" /usr/bin/ssh-ws-pro
    chmod 755 /usr/bin/ssh-ws /usr/bin/ssh-ws-pro
    mkdir -p "$DEST_DIR/bin"
    cp "$SRC_DIR/bin/ssh-ws" "$DEST_DIR/bin/ssh-ws"
    chmod 755 "$DEST_DIR/bin/ssh-ws"
    echo "[OK] Binario ssh-ws instalado en /usr/bin/ssh-ws y /usr/bin/ssh-ws-pro."
  else
    echo "[AVISO] bin/ssh-ws pesa solo $_tam_bin bytes, no parece el binario (debe ser ~3.2 MB). Se ignora."
  fi
else
  echo "[AVISO] No hay bin/ssh-ws en la carpeta del panel: se usara el proxy Python."
  echo "        El modo SSL/TLS Proxy + Custom Payload puede fallar sin el binario."
  echo "        Copia el binario de Lupita a bin/ssh-ws y reinstala (ver README, v3.6)."
fi

for _f in config users.db users_hwid.db users_token.db users_demo.db xray.db banner.html; do
  if [ -f "/tmp/feerlicht-v3-$_f.bak" ]; then
    cp "/tmp/feerlicht-v3-$_f.bak" "$DEST_DIR/$_f"
    rm -f "/tmp/feerlicht-v3-$_f.bak"
  fi
done
mkdir -p "$DEST_DIR"
touch "$DEST_DIR/config" "$DEST_DIR/users.db" "$DEST_DIR/users_hwid.db" "$DEST_DIR/users_token.db" "$DEST_DIR/users_demo.db" "$DEST_DIR/xray.db" 2>/dev/null || true
chmod 600 "$DEST_DIR/config" "$DEST_DIR/users.db" "$DEST_DIR/users_hwid.db" "$DEST_DIR/users_token.db" "$DEST_DIR/users_demo.db" "$DEST_DIR/xray.db" 2>/dev/null || true
# Migracion v3.1 (idempotente): un users.db viejo con filas hwid/token/demo
# se parte en su archivo. Solo mueve filas que no esten ya en el destino
# y deja en users.db solo las NORMAL (o sin tipo). Si no hay nada que
# mover, no toca nada.
if [ -s "$DEST_DIR/users.db" ]; then
  for _tipo in hwid token demo; do
    _dest="$DEST_DIR/users_${_tipo}.db"
    touch "$_dest" 2>/dev/null || true
    while IFS='|' read -r _u _e _g _i _s _t _c; do
      [ -n "$_u" ] || continue
      [ "$_t" = "$_tipo" ] || continue
      grep -q "^${_u}|" "$_dest" 2>/dev/null || grep "^${_u}|" "$DEST_DIR/users.db" 2>/dev/null >> "$_dest"
    done < "$DEST_DIR/users.db"
  done
  awk -F'|' '$6=="normal" || $6=="" {print}' "$DEST_DIR/users.db" > "$DEST_DIR/users.db.tmp" 2>/dev/null     && mv "$DEST_DIR/users.db.tmp" "$DEST_DIR/users.db"
  chmod 600 "$DEST_DIR/users.db" "$DEST_DIR/users_hwid.db" "$DEST_DIR/users_token.db" "$DEST_DIR/users_demo.db" 2>/dev/null || true
  echo "Migracion de bases de usuarios revisada (v3.1: una base por tipo)."
fi

ln -sf "$DEST_DIR/panel.sh" /usr/local/bin/feerlicht
chmod +x /usr/local/bin/feerlicht
ln -sf "$DEST_DIR/panel.sh" /usr/local/bin/menu
chmod +x /usr/local/bin/menu

echo ""
echo "[OK] LICHT PANEL v3.6 instalado."
echo "  Panel : $DEST_DIR/panel.sh"
echo "  Modulos: $DEST_DIR/core/ (common, ssh, sshws, motor, xray, ssl_domain, system, menu)"
echo "  Proxy : $DEST_DIR/core/ws_proxy.py"
echo "  Datos : $DEST_DIR/config, users.db, users_hwid.db, users_token.db," 
 echo "          users_demo.db, xray.db (permisos 600)"
echo ""
echo "Para abrirlo corre:"
echo "  menu"
echo "  (tambien funciona: feerlicht)"
echo ""
echo "Primeros pasos dentro del panel:"
echo "  [4] -> [1]  Instalar / Actualizar Motor (HAProxy + SSH-WS)"
echo "  [1] -> [1]  Crear nuevo usuario -> [1] Normal"
echo ""
echo "Antes, revisa en DigitalOcean el Firewall de la nube"
echo "(Networking -> Firewalls): debe dejar pasar 22, 80 y 443."
