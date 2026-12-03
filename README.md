# LICHT PANEL — FEERLICHT VPS PREMIUM v3.6 (MODULAR, simple, solo Termius)

**LICHT PANEL** es la firma de Fernando; FEERLICHT es el subtítulo.
El encabezado de todos los menús dice `LICHT PANEL — FEERLICHT VPS
PREMIUM v3.6`. El panel es portable: no trae ningún dominio, IP,
usuario, contraseña, llave ni token real — todo se detecta o se pide
en pantalla — así que el mismo zip sirve en cualquier VPS limpia
con Ubuntu 24.04 y root (ver "Cómo instalarlo en otra VPS").

Panel propio para un Droplet/VPS con Ubuntu 24.04, usuario
`root`, instalación limpia (DigitalOcean, AWS, Oracle, etc.). Sin llave de licencia, sin código de
Golbert y sin copiar DARNIX. La **estructura** es la de Golbert VPS
v2.3 LTS, que Fernando mostró en capturas: un módulo por cada cosa,
en vez de un solo archivo gigante. El **código** es propio, heredado
del FEERLICHT v2.0 (un solo archivo, 1701 líneas) que ya funcionó en
Ohio, ahora partido en módulos para que sea fácil de arreglar.

Golbert completo tiene 27,148 líneas; los módulos más grandes son
`webpanel.sh` (2,897), `bot.sh` (2,202), `master.py` (2,096),
`dtmod.sh` (1,912) y `user.sh` (1,470). Esta réplica **no** copia
eso: Fernando pidió simple, solo Termius. v3.4 tiene las mismas funciones que v3.3, solo cambia la vista (neón en los submenús).

## Cambios en v3.6 (ruta DARNIX: SSH crudo → sshd:2222 + binario ssh-ws, 2026-12-03)

**El bug seguía:** v3.5 arregló el relevo en el Python (`ws_proxy.py` ya no reempaquetaba en frames 0x82), pero en Ocean el modo SSL/TLS Proxy → SSH (Custom Payload) siguió fallando igual después del 101: `Illegal packet size (Packet Length: 1231976033) (Packet Content: Inval)`, incluso después de reinstalar el motor [4] → [1]. El Python no era toda la diferencia.

**Lo que tiene DARNIX en Lupita (y LICHT no tenía):** al desarmar Lupita se vio que su HAProxy no manda todo al ssh-ws. Su `ssl_frontend` tiene `acl acl_payload req.payload(0,7) -m bin 5353482d322e30` (hex de ASCII `SSH-2.0`) y `use_backend bot_ftvpn_backend if acl_payload`, y ese backend es `127.0.0.1:2222`, sshd directo, sin pasar por ssh-ws. Solo el payload HTTP/GET va al ssh-ws en 10015 (`use_backend ssh_backend if is_custom_payload !is_xray_path`). Además sshd en Lupita escucha en los puertos 22, 2222 y 2223, y el ssh-ws es un binario (`/usr/bin/ssh-ws` v1.3-Stable de Risqi Nur Fadhilah, 3.2 MB), no Python.

**El fix (motor + ssh-ws, nada de menús ni vista):**
1. **HAProxy (`core/motor.sh`, `generar_haproxy_cfg`):** nueva ACL `acl_ssh_raw req.payload(0,7) -m bin 5353482d322e30` y `use_backend ssh_direct if acl_ssh_raw` antes que las de Xray (el SSH crudo nunca empieza como una ruta Xray), y ACL `is_custom_payload req.payload(0,20) -m reg -i (HTTP|GET|POST|PUT|OPTIONS|CONNECT)` con `use_backend ssh_ws if is_custom_payload` después de las de Xray, para que un GET de VLESS/VMess/Trojan siga yendo a Xray y no al ssh-ws. El backend `ssh_direct` (antes apuntaba a 127.0.0.1:22 y ninguna regla lo usaba) ahora es `127.0.0.1:2222`. El `default_backend` sigue siendo `ssh_ws`.
2. **sshd (`core/motor.sh`, `asegurar_puertos_sshd`, llamado desde `asegurar_password_auth`):** agrega `Port 22`, `Port 2222` y `Port 2223` a `/etc/ssh/sshd_config` solo si faltan (sin duplicar), y se valida con `sshd -t` antes de reiniciar SSH, igual que el cambio de `PasswordAuthentication`.
3. **ssh-ws binario (`core/motor.sh` `instalar_ws_proxy` + `core/sshws.sh`):** si ya existe `/usr/bin/ssh-ws` ejecutable en el VPS, el servicio `ssh-ws` usa el binario (`/usr/bin/ssh-ws -b 0.0.0.0 -p 10015 -t 127.0.0.1:22 -l /var/log/ssh-ws.log --auth-log /var/log/auth.log --api-port 8081`). Si además existe `/usr/bin/ssh-ws-pro`, se levanta una segunda instancia en el puerto 10080 (`ssh-ws-pro.service`, api 8082, log `/var/log/ssh-ws-pro.log`). Si no existe el binario, sigue el Python propio en 10015,10080 como en v3.2–v3.5. En pantalla dice cuál quedó en uso: "SSH-WS binario DARNIX" o "SSH-WS Python".
4. **Binario integrado en el panel (carpeta `bin/`):** el panel ya no depende de que el VPS de Lupita siga existiendo. La carpeta trae `bin/ssh-ws.README` (marcador) y, cuando se le ponga el binario real, `bin/ssh-ws`. `install.sh` lo instala: si `bin/ssh-ws` existe y pesa más de 1 MB, lo copia a `/usr/bin/ssh-ws` y a `/usr/bin/ssh-ws-pro` (mismo binario) con chmod 755, y avisa si su md5 no coincide con el esperado `69a9e0115ea117bd0d77aa4a3f84367c`; si no hay `bin/ssh-ws`, avisa que seguirá con el Python y que SSL+Payload puede fallar. El binario real **todavía no está en el zip** (no lo tenemos aquí, solo está en Lupita): hay que ponerlo siguiendo el paso siguiente.
5. `core/ws_proxy.py` no cambia en v3.6.

**Cómo meter el binario en el panel (una sola vez, para no depender de Lupita):** la única copia que existe es la de Lupita (`/usr/bin/ssh-ws`, v1.3-Stable de Risqi Nur Fadhilah, ~3.2 MB, md5 `69a9e0115ea117bd0d77aa4a3f84367c`); no se encontró una URL pública para descargarlo, así que hay que sacarlo de ahí:
1. En Termius, en la pestaña de **Lupita**, copia el binario a Ocean (ya en curso):
```
scp /usr/bin/ssh-ws root@<IP-de-Ocean>:/usr/bin/ssh-ws
```
Te pedirá la contraseña de root de Ocean, se escribe ahí en Termius, no en el chat.
2. Descarga ese mismo archivo de Ocean a tu teléfono/PC (Termius → SFTP, o `scp` a tu PC) y súbelo al repo de GitHub `feerlicht/licht-panel` con el nombre `bin/ssh-ws` (o mándaselo a Muse para que lo ponga en el zip).
3. Desde entonces, cualquier VPS nueva que instale el panel con el comando de una línea ya trae el binario automáticamente, sin que Lupita tenga que seguir existiendo.

**Para actualizar Ocean (y Ohio después, igual):** primero copiar el binario de Lupita a Ocean, una sola vez, en la pestaña de Termius de **Lupita** (ahí sí existe el archivo; en Ocean el `scp` da `No such file or directory` porque se corre en el servidor equivocado):
```
scp /usr/bin/ssh-ws root@<IP-de-Ocean>:/usr/bin/ssh-ws
```
Te pedirá la contraseña de root de Ocean, se escribe ahí en Termius, no en el chat. Luego subir v3.6 al repo (y, si ya tienes el binario descargado, súbelo también como `bin/ssh-ws` para que las próximas instalaciones ya lo traigan), reinstalar con el comando de una línea (conserva dominio, config y cuentas), y en el panel [4] → [1] reinstalar el motor. Después probar en Injector el modo SSL/TLS Proxy → SSH (Custom Payload) con SNI www.fahorro.com. **v3.6 no se probó en vivo en ningún VPS: el Injector dirá si la ruta DARNIX era lo que faltaba.**

## Cambios en v3.5 (fix SSL/TLS Proxy + Custom Payload, 2026-12-03)

**El bug:** en Ohio y Ocean (LICHT v3.4) el modo SSL/TLS Proxy → SSH (Custom Payload) de HTTP Injector llegaba al 101 pero luego fallaba con `Illegal packet size (Packet Length: 1231976033) (Packet Content: Inval)` — 1231976033 es 0x496E7661, ASCII "Inva", o sea que el Injector no recibía un banner SSH limpio. En Lupita (DARNIX) ese mismo modo sí funciona. El método Telcel por puerto 80 sí conectaba en Ocean, así que el fallo era solo este modo.

**La causa:** `core/ws_proxy.py` v3.4, después del 101, reempaquetaba las respuestas de sshd en frames WebSocket binarios 0x82. El Injector, en ese modo, espera SSH crudo después del 101, no frames, así que leía el frame como si fuera un paquete SSH y fallaba.

**El fix (solo `core/ws_proxy.py`, nada de menús ni vista):** estilo Golbert (`relay()` + `_find_ssh_offset()`): después del 101 se lee el primer dato del cliente; si viene en un frame WebSocket se desempaqueta (unmask, 126/127, ping → pong con frame 0x8A, única excepción), se busca `SSH-` y se pasa a sshd solo desde ahí; después de eso el relevo es crudo en los dos sentidos, sin reempaquetar nada. El banner de sshd llega al cliente tal cual, `SSH-2.0-...`. Si el cliente no manda nada en 5 s (espera el banner del servidor), el relevo crudo empieza vacío. Puertos (10015,10080), 101 con `Server: cloudflare`, timeouts y helpers sin cambio.

**Para actualizar Ohio / Ocean:** subir v3.5 al repo, reinstalar con el comando de una línea (conserva dominio, config y cuentas), y luego en el panel [4] → [1] reinstalar el motor para que `ssh-ws` tome el nuevo `ws_proxy.py` (o `systemctl restart ssh-ws`). Después probar en Injector el modo SSL/TLS Proxy → SSH (Custom Payload) con SNI www.fahorro.com.

## Cambios en v3.4 (solo vista, submenús neón estilo DARNIX)

Ningún cambio funcional: mismo motor, mismas cuentas, mismos puertos, mismos menús [1]–[7], [88] y [0] en el mismo orden, mismos números y etiquetas en cada submenú. Solo se ven distinto:

1. **Títulos de submenú en caja amarilla/naranja** estilo DARNIX (solo ASCII, seguro en Termius): GESTION DE CUENTAS SSH / VPN, ADMINISTRACION XRAY / V2RAY, MOTOR UNIFICADO, DOMINIO Y BANNER, SISTEMA Y SEGURIDAD, AJUSTES DEL PANEL, y las pantallas de crear/eliminar/lista/backup de SSH y de dominio.
2. **Opciones con `>`** estilo DARNIX: `[1] > Crear nuevo usuario...`, `[0] > Volver`, en colores neón alternos; `[0]` y `[88]` en rojo.
3. **Pie rojo bajo cada submenú:** `PULSA ENTER PARA VOLVER AL MENU ANTERIOR`, y el prompt `Selecciona una opcion:` en amarillo en negrita.
4. **Barras de uso en el menú principal:** RAM y DISCO como `[|||||.....] 363M/961M (38%)`, CPU como carga, y barra roja al final: `VERSION SCRIPT: LICHT PANEL v3.4`.
5. **Se quitó la línea duplicada `FEERLICHT VPS PREMIUM`** que salía sola bajo el arte ASCII de LICHT; el arte y la línea de título `LICHT PANEL — FEERLICHT VPS PREMIUM v3.4` se quedan.
6. **Dos columnas: NO se hizo.** En Termius reordenaría visualmente las opciones y podría confundir; el menú principal sigue en una columna.

Para actualizar un Droplet que ya tiene v3.3 instalado (con dominio, motor y cuentas), basta correr de nuevo el comando de una línea: baja v3.4 de GitHub y `install.sh` conserva `config` y las bases de datos.

## Cambios en v3.3 (solo vista, estilo neón como Golbert)

Ningún cambio funcional: mismo motor, mismas cuentas, mismos puertos, mismos menús [1]–[7], [88] y [0] en el mismo orden. Solo se ve distinto:

1. **Colores neón en la cabecera y el menú** (`core/common.sh`, `core/menu.sh`). Ayudas nuevas `linea_neon`, `estado_neon` y `banner_licht` con códigos ANSI (cian, magenta, amarillo, verde, azul). Si la salida no es una terminal o está `NO_COLOR`, los colores quedan vacíos y el texto sale plano y legible; `FORCE_COLOR=1` los fuerza para pruebas.
2. **Banner ASCII propio de LICHT** (solo caracteres ASCII, seguro en Termius) encima del nombre `LICHT PANEL — FEERLICHT VPS PREMIUM v3.3`.
3. **Estados en color:** `[ON]` en verde, `[OFF]` en rojo, `[--]` en gris. Las etiquetas OS / IP / Dominio / CPU-RAM / Usuarios / Cuentas van en cian y los valores en blanco/amarillo.
4. **Menú en colores alternos** (una opción por color neón) y el prompt `Selecciona una opcion:` en amarillo en negrita.

Para actualizar un Droplet que ya tiene v3.2 instalado y todavía sin dominio, sin motor y sin cuentas, basta correr de nuevo el comando de una línea: baja v3.3 de GitHub y `install.sh` conserva `config` y las bases de datos.

## Cambios en v3.2 (del análisis de Golbert, archivos 01–09)

Todo con código propio, inspirado en la estructura y los nombres de
función de Golbert, sin copiar su código, sin llave ni token.

1. **HAProxy con un solo frontend (`generar_haproxy_cfg`, core/motor.sh).**
   Antes había un frontend por puerto (80, 2082, 8080, 443). Ahora hay
   un `frontend multi_front` que escucha en `*:80` y `*:443 ssl crt
   <CERT_DIR>/<dominio>.pem alpn http/1.1,h2`, con `tfo` opcional
   (TCP Fast Open, activado por defecto), `tcp-request inspect-delay
   300ms`, y 6 ACLs sobre `req.payload(0,512)`: `is_grpc_path`
   (`/vless-grpc /vmess-grpc /trojan-grpc /ss-grpc`),
   `is_vless`, `is_vmess`, `is_trojan`, `is_ss`, `is_xhttp`.
   `use_backend grpc_router` si es gRPC, si no `vless_ws` (10002),
   `vmess_ws` (10001), `trojan_ws` (10003), `ss_ws` (10004,
   reservado), `vless_xhttp` (10005), y `default_backend ssh_ws`
   (127.0.0.1:10015). `backend grpc_router` va a
   `127.0.0.1:10020 send-proxy-v2`, y `frontend grpc_front` escucha
   en `127.0.0.1:10020 accept-proxy proto h2` y reparte
   `/vmess-grpc` → 10011, `/vless-grpc` → 10012, `/trojan-grpc` →
   10007. Global: `tune.bufsize 65536`, `tune.maxrewrite 16384`,
   `maxconn 20000`; defaults: `mode tcp`, `dontlognull`,
   `tcp-smart-accept`, `tcp-smart-connect`, `splice-auto`, timeouts
   connect 5s, client/server/tunnel 24h. La config se escribe a
   `haproxy.cfg.new`, se valida con `haproxy -c` y **solo entonces**
   se mueve a su lugar (atómico; no se repite el bug del `.new` de
   Xray). Los puertos 2082/8080 quedan como frontends extra
   opcionales que solo van a `ssh_ws` (el camino principal es 80/443).
2. **Certificado con prioridad LE → existente → autofirmado
   (`sincronizar_cert_haproxy`, core/motor.sh + core/ssl_domain.sh).**
   Si `force=1` o no hay cert de Let's Encrypt, corre `certbot
   certonly --standalone --preferred-challenges http
   --non-interactive --agree-tos --keep-until-expiring --cert-name
   <dominio> -m admin@<dominio> -d <dominio>` (si falla, sigue, `||
   true`). Prioridad: 1) LE válido → se arma
   `${CERT_DIR}/<dominio>.pem`, copia a `cert/fullchain.crt` +
   `cert/private.key` (600); 2) cert ya guardado en
   `/etc/feerlicht-panel-v3/cert/`; 3) autofirmado 10 años con
   `openssl req -x509 -days 3650` (compatible CF Full/Flexible).
   Hook de renovación: `/etc/letsencrypt/renewal-hooks/deploy/
   99-feerlicht-haproxy.sh` (nombre feerlicht, no golbert), que
   vuelve a armar el `.pem`, `chmod 600` y hace `reload` (o
   `restart`) de HAProxy.
3. **SSH-WS como servicio propio (`core/sshws.sh` + `activar_ssh_ws`).**
   Antes el proxy solo vivía en una plantilla `feerlicht-ws@.service`.
   Ahora `core/sshws.sh install` crea `/etc/systemd/system/
   ssh-ws.service` con `ExecStart=/usr/bin/python3
   /usr/local/bin/feerlicht-ws-proxy.py`, `SSHWS_PORTS=10015,10080`,
   `Restart=always`, y `activar_ssh_ws()` hace `daemon-reload` +
   `enable --now ssh-ws` + `restart ssh-ws`. El proxy (`ws_proxy.py`)
   ahora escucha en los dos puertos (lee `SSHWS_PORTS` del entorno),
   responde el 101 con `Server: cloudflare`, tiene
   `BIND 127.0.0.1`, SSH 22, `BUFFER 65536`, `IDLE 600`,
   `tune_sock` (TCP_NODELAY + SO_KEEPALIVE), `_extract_ws_key`,
   `_build_handshake_response`, `_looks_like_http` (detecta
   GET/POST/CONNECT/PUT/HEAD/OPTIONS/PATCH/MKCOL/DELETE y descarta
   `SSH-`) y `_find_ssh_offset`.
4. **Xray con log/dns/policy y `.new` validado (`core/xray.sh`).**
   `escribir_xray_config_optimizado()` ahora escribe la config
   completa: log (`access /var/log/xray/access.log`, `error
   /var/log/xray/error.log`, `loglevel warning`), dns
   (`queryStrategy UseIPv4`, `disableCache false`, `disableFallback
   false`, `disableFallbackIfMatch true`, servidores
   `tcp+local://1.1.1.1`, `tcp+local://1.0.0.1`,
   `tcp+local://8.8.8.8`, `tcp+local://8.8.4.4`, `1.1.1.1`,
   `8.8.8.8`, `9.9.9.9`), policy nivel 0 (`handshake 4`,
   `connIdle 600`, `uplinkOnly 2`, `downlinkOnly 5`,
   `statsUserUplink/Downlink false`, `bufferSize 512`) y system
   (`statsInboundUplink/Downlink false`). Se escribe a `.new` y
   `xray_apply_tmp()` la prueba con `xray run -test -format json
   -c` y solo entonces la mueve. Inbounds nuevos: VMess gRPC
   10011, VLESS gRPC 10012 y VLESS XHTTP 10005 (`/xhttp`).
5. **Generadores de links y fichas por protocolo (`core/xray.sh`).**
   `generar_link_vmess_tls/ntls/grpc`,
   `generar_link_vless_tls/ntls/grpc/xhttp`,
   `generar_link_trojan_ws_tls/ntls/grpc`, más
   `mostrar_ficha_vmess/vless/trojan/xhttp`,
   `listar_usuarios_vmess/vless/trojan/xhttp`,
   `renovar/eliminar_vmess/vless/trojan/xhttp` y `xray_apply_tmp()`.
   El menú Xray tiene ahora [8] Ver ficha/links y [9] Renovar.
   TLS = 443 con SNI = dominio; ntls = 80 sin TLS; gRPC = 443 TLS
   con `serviceName <proto>-grpc`.

## Cambios en v3.1 (aprobados por Fernando el 2026-12-02)

1. **Xray se instala con el script oficial**, como Golbert
   `install_engine()`: `bash -c "$(curl -4 -fsSL
   https://github.com/XTLS/Xray-install/raw/main/install-release.sh)"
   @ install`. Después, si existe `/etc/systemd/system/xray.service`,
   se aplica `sed -i 's/User=nobody/User=root/g'` y
   `systemctl daemon-reload` (el servicio que instala el script corre
   como `nobody` y no puede leer los configs de `/etc/xray`). Si la
   instalación de Xray falla, el motor **no** falla: avisa, SSH y
   HAProxy quedan ON, igual que en v3.0. La prueba de configs sigue
   siendo siempre con `xray run -test -format json -c`.
2. **Una base de usuarios por tipo**, como Golbert, todas con el mismo
   formato `usuario|expiracion|gb|ip_limite|estado|tipo|creado` y
   permiso 600: `users.db` (NORMAL), `users_hwid.db` (HWID),
   `users_token.db` (TOKEN) y `users_demo.db` (DEMO, expiración con
   fecha y hora). Crear escribe en el archivo de su tipo; buscar,
   listar, renovar, cambiar clave/límite, bloquear, online, backup y
   purga leen los 4; borrar usa comparación exacta
   `awk -F'|' '$1!=u'` en los 4 archivos, sin regex, para no borrar a
   otro usuario por un punto en el nombre. **Migración:** si un
   `users.db` viejo (v3.0, todo en uno) trae filas hwid/token/demo,
   `install.sh` y el panel (`migrar_db_usuarios()`, al arrancar)
   las mueven a su archivo, sin duplicarlas, y dejan en `users.db`
   solo las NORMAL. Es idempotente: correrlo dos veces no duplica
   nada. El menú y el uso en Termius **no cambian** para Fernando.

## Archivos

```
feerlicht-panel-v3/
├── panel.sh            Lanzador: detecta la carpeta, carga core/*.sh, abre el menú
├── install.sh          Instalador local (SFTP): copia todo a /etc/feerlicht-panel-v3/ y crea `feerlicht`
├── install-remote.sh   Instalador remoto en una línea (estilo Golbert, sin llave):
│                       baja el panel de TU repo de GitHub y corre install.sh
├── licht-panel-v3.6.zip  Zip compartible: panel.sh, install.sh, README.md, bin/ y core/
│                       (sin secretos, sin bases de datos de prueba; el binario
│                       real bin/ssh-ws NO va en el zip todavía, ver bin/ssh-ws.README)
├── README.md           Esta guía
└── core/
    ├── common.sh       Utilidades, config, cabecera, contadores, DB
    │                   (users.db / users_hwid.db / users_token.db /
    │                   users_demo.db, una por tipo, formato |, 600)
    ├── ssh.sh          Cuentas SSH: crear, renovar, borrar, bloquear, lista,
    │                   online/kick, backup, banner, menú SSH
    ├── motor.sh        Motor HAProxy + SSH-WS (instalar, reparar, desinstalar motor)
    │                   (v3.2: un solo frontend multi_front + grpc_front)
    ├── sshws.sh        Instalador del servicio ssh-ws (10015,10080)
    ├── xray.sh         Xray opcional: VMess, VLESS, Trojan (un proceso por protocolo)
    ├── ssl_domain.sh   Dominio y SSL, banner HTML, menú Dominio
    ├── system.sh       Sistema, puertos, root SSH seguro, ajustes, desinstalar
    ├── menu.sh         Menú principal
    └── ws_proxy.py     Proxy WS interno 127.0.0.1:10015 -> SSH 22 (Python, solo stdlib)
```

Cada módulo lleva al final una sección "Nombres estilo Golbert
(wrappers, código propio)": las funciones con los nombres que
Golbert usa en sus capturas (`crear_usuario`, `eliminar_usuario`,
`renovar_usuario`, `cambiar_contrasena`, `bloquear_usuario`,
`desbloquear_cuenta_sistema`, `detalles_usuario`,
`mostrar_ficha_cuenta`, `lista_usuarios`, `usuarios_online`,
`calcular_dias_restantes`, `demo_vencido`, `es_usuario_vpn_valido`,
`expulsar_usuario_completo`, `conexiones_ssh_usuario`,
`limite_conexiones`, `activar_ssh_ws`, `install_engine`,
`repair_engine`, `uninstall_engine`, `generar_haproxy_cfg`,
`sincronizar_cert_haproxy`, `generar_o_vincular_cert`,
`tramitar_ssl`, `renovar_ssl_dominio`, `ver_estado_cert`,
`instalar_hook_renovacion`, `guardar_dominio`,
`obtener_dominio_actual`, `verificar_cloudflare_ip`,
`escribir_xray_config_optimizado`, `es_usuario_cloud_o_admin`,
`aplicar_autoroot_cloud`, `aplicar_config_root_ssh`,
`obtener_puertos_ssh_activos`, `gestionar_puerto_ssh`,
`reiniciar_ssh_seguro` — con `sshd -t` antes de reiniciar, como
Golbert —, `abrir_puerto_fw` / `cerrar_puerto_fw` /
`combinar_puertos` / `excluir_puertos` / `puerto_en_uso` /
`puerto_escuchando_en_vivo` / `extraer_puertos_vivos`,
`optimizar_red_y_dns_sistema`, `mostrar_resumen_estado`,
`mostrar_metodos_activos`, `obtener_ip_publica`, `format_bytes`,
`leer_conf_valor`, `sincronizar_db`, `db_actualizar_campo`,
`db_eliminar_usuario`). En `ws_proxy.py` están
`tune_sock`, `close_quiet`, `_extract_ws_key`,
`_build_handshake_response`, `_looks_like_http`,
`_find_ssh_offset`, `relay`, `handle`, `serve_port`, `main`.
Son envoltorios sobre la lógica propia de v1.4/v2.0, no código
copiado de Golbert.

## Menú principal (igual que Golbert v2.3 / FEERLICHT v2)

```
  LICHT PANEL — FEERLICHT VPS PREMIUM v3.6
  OS, IP, Dominio, CPU/RAM, Usuarios creados / en línea
  Cuentas: SSH / VMESS / VLESS / TROJAN
  SSH [ON]  HAPROXY [ON]  XRAY [ON/OFF]  NGINX [ON]  SSH-WS [ON]  SSL/TLS [ON]
  [1] GESTIÓN DE CUENTAS SSH / VPN
  [2] ADMINISTRACIÓN SSH (Usuarios, Límite, HWID)
  [3] ADMINISTRACIÓN XRAY / V2RAY (VMess, VLESS, Trojan)
  [4] INSTALADORES Y GESTOR DE PROTOCOLOS (Motor HAProxy+Xray+SSH-WS)
  [5] SISTEMA Y SEGURIDAD (Firewall, Puertos, Specs, Speedtest)
  [6] DOMINIO Y BANNER (sin bot ni panel web)
  [7] AJUSTES DEL PANEL (Actualizar, Root, Idioma)
  [88] DESINSTALAR SCRIPT
  [0] SALIR
```

### [1] / [2] Gestión de cuentas SSH

Igual que en el video de Golbert: TOTAL / ACTIVOS / POR VENCER /
VENCIDOS / BLOQUEADOS, EN LÍNEA / CONEXIONES / ÚLTIMO / TRÁFICO,
y: crear (Normal/HWID/Token/Demo), eliminar / purga vencidos,
renovar, cambiar contraseña, límite de conexiones, detalles /
ficha, bloquear/desbloquear, lista, online con Kick, backup /
restaurar, banner.

Crear pregunta, como Golbert: tipo (1 Normal, 2 HWID, 3 Token,
4 Demo por minutos), nombre, contraseña (dos veces, **no se
guarda**), días [Enter = 30], límite de conexiones [Enter = 2],
límite de GB [Enter = 0 Ilimitado]. Demo pide minutos en vez
de días. HWID y Token no tienen bloqueo real por dispositivo
en v3: se crea la misma cuenta normal y se anota el tipo.

La ficha al crear (lista para WhatsApp):

```
Usuario, Pass, Vence, Límite, IP Server, Subdominio
SSH Directo: 22, WS/SSL: 80, 443, SSL/TLS: 443
PAYLOAD SUGERIDO (WS / HTTP):
GET / HTTP/1.1[crlf]Host: <dominio>[crlf]Upgrade: websocket[crlf]Connection: Upgrade[crlf][crlf]
```

### [4] Motor Unificado

```
[1] Instalar / Actualizar Motor
[2] Optimizar / Reparar Motor (Turbo DNS, Conserva Cuentas)
[3] Renovar Certificado SSL / Cambiar Subdominio HAProxy
```

Instalar hace [1/5]-[5/5]: liberar 80/443, certificado SSL (prioridad LE → existente → autofirmado, v3.2),
instalar Xray Core con el **script oficial de XTLS**
(`curl -4 -fsSL .../Xray-install/raw/main/install-release.sh`,
luego `User=nobody` -> `User=root` en xray.service, opcional, no
bloquea), activar SSH-WS interno (127.0.0.1:10015) y configurar
HAProxy Multi-Protocolo. El reparar conserva las cuentas. Stunnel
está solo como stub (`instalar_stunnel` avisa que no se instala):
Fernando usa SSH directo y SSL/TLS por HAProxy en el 443.

Arquitectura (igual que Golbert, código propio):

```
HAProxy frontend multi_front *:80 + *:443 (TLS, cert /etc/haproxy/<dominio>.pem)
  -> gRPC a grpc_router 127.0.0.1:10020 -> grpc_front -> VMess 10011 / VLESS 10012 / Trojan 10007
  -> /vless* a Xray 10002, /vmess* a 10001, /trojan* a 10003, /ss* a 10004, /xhttp a 10005
  -> resto a ssh-ws 127.0.0.1:10015; SSH-2.0 crudo a 127.0.0.1:22
HAProxy frontends extra opcionales 2082/8080 -> solo ssh-ws
ssh-ws: servicio ssh-ws, Python en 127.0.0.1:10015,10080, 101 con "Server: cloudflare"
```

El proxy WS es el de FEERLICHT v1.4/v2.0 (handshake RFC6455
completo con `Sec-WebSocket-Accept` + desempaquetado de frames
WebSocket de Cloudflare). Si existe `/usr/bin/ssh-ws` (binario
DARNIX del VPS viejo), se usa ese en vez del Python. El panel
también pone `PasswordAuthentication yes` en sshd (en Ohio el
101 llegaba pero el login fallaba por eso) y valida con
`sshd -t` antes de reiniciar SSH.

### [3] Xray / V2Ray (opcional, nunca bloquea SSH)

Un proceso por protocolo (como DARNIX), configs en
`/etc/xray/<proto>/config.json`, servicios
`feerlicht-xray-vmess`, `feerlicht-xray-vless`,
`feerlicht-xray-trojan`. Puertos internos: VMess 10001, VLESS
10002, Trojan WS 10003, Trojan gRPC 10007. Rutas WS:
`/vmess-ws`, `/vless-ws`, `/trojan-ws` (NO `/whatever/...`).

**Instalación (v3.1):** Xray Core se instala con el script oficial
de XTLS (ver Motor arriba) y se cambia `User=nobody` por
`User=root` en `/etc/systemd/system/xray.service` si existe.

**Xray 26.11.9:** el panel siempre prueba con
`xray run -test -format json -c` (sin eso la prueba falla por
el bug del archivo `.new`, que rompió Golbert en Ohio). Si Xray
rechaza la config, avisa, conserva la anterior y **SSH sigue
ON**: el motor nunca se bloquea por un fallo de Xray.

### [6] Dominio y banner

```
[1] Gestor de Dominio y Certificado SSL
[2] Configurar Banner HTML
```

Gestor de dominio: configurar nuevo subdominio, re-certificar,
ver estado y días restantes, hook de auto-renovación certbot.

Orden Cloudflare (como Fernando lo pidió): 1) registro A en
**GRIS (Solo DNS)** para sacar el certificado, 2) configurar el
dominio en el panel, 3) volver a **NARANJA (Proxied)** para usar
HTTP Custom. Si el dominio ya está en Proxied (resuelve a IPs de
Cloudflare, p. ej. 104.21.6.175 / 172.67.135.19), el panel avisa
y pregunta: *"¿Usar el dominio igual usando SSL autofirmado
(ideal Nube Naranja)? (s/n)"* — si dice que sí, crea un
certificado autofirmado de 10 años. Si está en gris y apunta a
la IP del Droplet, saca Let's Encrypt con certbot.

### [5] Sistema y Seguridad

Especificaciones, puertos que escuchan (`ss -tlnp`), firewall
`ufw allow 22,80,443,2082,8080`, medir velocidad
(`speedtest-cli --simple`) y TCP BBR.

### [7] Ajustes del Panel

Ver versión, cambiar contraseña de root (con `passwd`, nunca
se escribe en el script) e idioma fijo en español.

### [88] Desinstalar

Pide escribir `SI` para confirmar. Para los servicios del panel
y borra los datos y el comando `feerlicht`. Las cuentas SSH del
sistema no se borran solas.

## Instalación en DigitalOcean, un paso a la vez

En Termius, entra al Droplet como **root** (en DigitalOcean el
usuario es `root`, no `ubuntu` como en AWS).

### 1. Subir la carpeta

En Termius, con SFTP, sube **toda la carpeta**
`feerlicht-panel-v3` (con `panel.sh`, `install.sh` y `core/`)
a `/root/`.

### 2. Instalar

```bash
cd /root/feerlicht-panel-v3
bash install.sh
```

Esto copia todo a `/etc/feerlicht-panel-v3/`, crea el comando
`feerlicht` y conserva `config`, `users.db`, `users_hwid.db`,
`users_token.db`, `users_demo.db` y `xray.db` si el panel ya
estaba instalado. Si el `users.db` viejo trae filas hwid/token/
demo, las migra a su archivo (ver "Cambios en v3.1").

### 3. Abrir el panel

```bash
feerlicht
```

En el primer uso te pide el dominio (o ENTER para dejarlo vacío
por ahora; se configura luego en [6] → [1]).

### 4. Instalar el motor

En el panel: **[4] → [1] Instalar / Actualizar Motor**.
Espera a que diga `[OK] Motor instalado` y que SSH, HAProxy y
SSH-WS queden ON. Si Xray queda OFF, no pasa nada: SSH funciona
igual (ver la nota de Xray 26.11.9 arriba).

Antes, en DigitalOcean, revisa el Firewall de la nube
(Networking → Firewalls): debe dejar pasar **22, 80 y 443**.
El panel también abre esos puertos con `ufw` en [5].

### 5. Crear la primera cuenta SSH

En el panel: **[1] → [1] Crear nuevo usuario → [1] Normal**.
Apunta la contraseña: solo se muestra una vez, no se guarda.

### 6. Probar en HTTP Custom (Telcel)

```
Payload Host : <tu-dominio>
Proxy remoto : 104.18.25.189:80
SSH Host     : <tu-dominio>:80
Usuario      : <la cuenta que creaste>
```

Debe dar `101 Switching Protocols` y conectar. Si da 302, revisa
que el proxy remoto y el SSH no estén intercambiados, y que el
dominio apunte a la IP del Droplet (en Proxied, NARANJA).

Para SSL/TLS directo (método OxxoCel): Host `<IP-del-Droplet>:443`,
SNI `www.fahorro.com`, sin proxy remoto.

## Instalación en una línea (como Golbert)

Golbert se instala con una sola línea que baja su script de internet.
LICHT PANEL tiene lo mismo, pero **sin llave, sin servidor de
licencias y desde TU propio repo de GitHub** (no desde el servidor
de nadie). El comando es este (reemplaza `feerlicht` por tu usuario
de GitHub):

```bash
apt update -y && apt install -y wget curl unzip git && wget -O install-remote.sh https://raw.githubusercontent.com/feerlicht/licht-panel/main/install-remote.sh && chmod +x install-remote.sh && ./install-remote.sh
```

Pasos previos, una sola vez:

1. **Crea un repo público en GitHub llamado `licht-panel`.**
   En github.com → New repository → nombre `licht-panel` →
   Public → Create. No pongas nada privado ahí: el panel no trae
   ningún dominio, IP, usuario, contraseña, llave ni token real.
2. **Sube el contenido de la carpeta `feerlicht-panel-v3/` a ese
   repo** (en la raíz del repo): `panel.sh`, `install.sh`,
   `install-remote.sh`, `README.md` y la carpeta `core/`.
   Puedes subirlo desde la web de GitHub (Add file → Upload files)
   o con git desde tu PC. El zip `licht-panel-v3.6.zip` trae todo
   junto para subirlo.
3. **Reemplaza `feerlicht` por tu usuario de GitHub** en dos
   lugares: en el comando de una línea de arriba, y en la línea
   `GITHUB_USER="feerlicht"` dentro de `install-remote.sh`
   (también súbelo ya cambiado al repo, así el comando baja la
   versión correcta).
4. **Corre ese comando como root** en cualquier VPS limpia con
   Ubuntu 24.04 (AWS, DigitalOcean, Oracle, etc.). El script
   instala git/wget/curl/unzip si faltan, clona tu repo a
   `/root/licht-panel` (y si git falla, baja el zip de `main`,
   lo descomprime y lo renombra), corre `bash install.sh` y
   luego abre el panel (`feerlicht`) o te imprime los pasos.

Diferencia con Golbert: Golbert te pide una **llave de licencia**
que se verifica en su servidor y caduca (la de Ohio vence
2027-05-03); LICHT PANEL **no pide llave, no verifica nada en
ningún servidor y no caduca**, porque el repo es tuyo y el código
es tuyo. Si un día cambias el panel, subes la nueva versión al
repo y la próxima instalación en una línea ya trae la nueva.

**El `install.sh` local sigue igual** para instalaciones por
SFTP (subes la carpeta y corres `bash install.sh`); el
`install-remote.sh` es solo la versión de una línea, estilo
Golbert, para no tener que subir nada por SFTP.

## Cómo instalarlo en otra VPS (compartible, portable)

El zip `licht-panel-v3.6.zip` (o la carpeta `feerlicht-panel-v3/`)
no trae ningún dominio, IP, usuario, contraseña, llave ni token
real: todo se detecta o se pide en pantalla. Sirve en **cualquier
VPS limpia con Ubuntu 24.04 y acceso root** — AWS, DigitalOcean,
Oracle, Kamatera, Vultr, etc. — y **no** se debe instalar encima
de Golbert ni de otro panel en el mismo servidor (pelean por los
puertos 80/443 y por HAProxy).

Pasos, uno a la vez, como root en Termius:

1. **Abrir puertos en el firewall de la nube** (AWS Security Group,
   DigitalOcean Networking → Firewalls, Oracle, etc.): dejar pasar
   **22, 80 y 443** (TCP). Sin esto, ni el panel ni HTTP Custom
   llegan al servidor.
2. **Subir el panel:** por SFTP, sube el zip (o toda la carpeta
   `feerlicht-panel-v3/`) a `/root/`. Si subiste el zip, descomprímelo
   ahí: `cd /root && unzip licht-panel-v3.6.zip`.
3. **Instalar:**
   ```bash
   cd /root/feerlicht-panel-v3
   bash install.sh
   ```
   Esto copia todo a `/etc/feerlicht-panel-v3/` y crea el comando
   `feerlicht`. No borra cuentas SSH que ya existan.
4. **Abrir el panel:**
   ```bash
   feerlicht
   ```
   En el primer uso te pide el dominio (o ENTER para dejarlo vacío
   por ahora; se configura luego en [6] → [1]).
5. **Poner el dominio [6] → [1]:** primero el registro A en
   Cloudflare en **GRIS (Solo DNS)** para sacar el certificado,
   configura el dominio en el panel, y luego vuelve a **NARANJA
   (Proxied)** para usar HTTP Custom. Si ya está en Proxied, el
   panel ofrece SSL autofirmado de 10 años ("ideal Nube Naranja").
6. **Instalar el motor [4] → [1]:** HAProxy + Xray + SSH-WS.
   Espera `[OK] Motor instalado` y que SSH, HAProxy y SSH-WS
   queden ON. Si Xray queda OFF, SSH funciona igual.
7. **Crear la primera cuenta [1] → [1] → [1] Normal.** Apunta la
   contraseña: solo se muestra una vez, no se guarda.
8. **Probar en HTTP Custom (Telcel):**
   ```
   Payload Host : <tu-dominio>
   Proxy remoto : 104.18.25.189:80
   SSH Host     : <tu-dominio>:80
   Usuario      : <la cuenta que creaste>
   ```
   Debe dar `101 Switching Protocols` y conectar. Para SSL/TLS
   directo (método OxxoCel): Host `<IP-de-la-VPS>:443`, SNI
   `www.fahorro.com`, sin proxy remoto.

## Archivos que crea el panel en el Droplet

```
/etc/feerlicht-panel-v3/panel.sh        lanzador
/etc/feerlicht-panel-v3/core/*.sh       modulos (common, ssh, motor, xray, ssl_domain, system, menu)
/etc/feerlicht-panel-v3/core/ws_proxy.py
/etc/feerlicht-panel-v3/config          IP, dominio, proxy Cloudflare
/etc/feerlicht-panel-v3/users.db        NORMAL: usuario|expiracion|gb|ip_limite|estado|tipo|creado
/etc/feerlicht-panel-v3/users_hwid.db   HWID:   mismo formato
/etc/feerlicht-panel-v3/users_token.db  TOKEN:  mismo formato
/etc/feerlicht-panel-v3/users_demo.db   DEMO:   mismo formato (fecha y hora)
/etc/feerlicht-panel-v3/xray.db         proto|nombre|uuid|expiracion|estado|creado
/etc/feerlicht-panel-v3/banner.html     banner HTML
/etc/ssh/banner-feerlicht.txt           banner SSH (texto plano)
/usr/local/bin/feerlicht                enlace al lanzador
/usr/local/bin/feerlicht-ws-proxy.py    proxy WS interno -> SSH 22 (10015,10080)
/etc/systemd/system/ssh-ws.service       servicio ssh-ws (ExecStart python3, SSHWS_PORTS=10015,10080)
/etc/feerlicht-panel-v3/cert/           cert guardado (fullchain.crt + private.key, 600)
/etc/letsencrypt/renewal-hooks/deploy/99-feerlicht-haproxy.sh  hook de renovacion
/etc/systemd/system/feerlicht-xray-<proto>.service
/etc/haproxy/haproxy.cfg                HAProxy multi-protocolo
/etc/haproxy/feerlicht.pem              certificado TLS para el 443
/etc/xray/<proto>/config.json           configs Xray por protocolo
```

Ningún archivo guarda contraseñas SSH. `xray.db` sí guarda UUIDs
y claves Trojan: permiso 600, no se comparte por chat. El panel
no trae ninguna IP, dominio, usuario, contraseña, llave ni token
real: todo se detecta (`hostname -I` / `curl ifconfig.me`) o se
pide en pantalla. La única IP fija es `104.18.25.189`, que es una
IP pública compartida de Cloudflare (no es de nadie).

## Qué está fuera de alcance a propósito

| Golbert | FEERLICHT v3.6 |
|---|---|
| Menú principal y submenú SSH v2.2 | Igual, mismo orden y misma ficha |
| Estructura modular (un archivo por módulo) | Igual, en `core/` |
| Motor HAProxy + Xray + SSH-WS | Igual, código propio |
| Dominio + SSL autofirmado / Let's Encrypt | Igual |
| Banner HTML | Igual |
| Xray con `-format json` | Arreglado: nunca bloquea SSH |
| Xray Core con script oficial + `User=root` | Igual en v3.1 |
| HAProxy un solo frontend + gRPC | **Igual en v3.2** (`multi_front` + `grpc_front`) |
| Cert LE → existente → autofirmado + hook | **Igual en v3.2** (`99-feerlicht-haproxy.sh`) |
| ssh-ws como servicio (10015,10080) | **Igual en v3.2** (`ssh-ws.service`) |
| Links TLS/ntls/gRPC/xhttp por protocolo | **Igual en v3.2** |
| Bases de usuarios por tipo (NORMAL/HWID/TOKEN) | Igual en v3.1 (+ DEMO en su propio archivo) |
| `sshd -t` antes de reiniciar SSH | Igual |
| Bot de Telegram (`bot.sh`, 2,202 líneas) | **No incluido** — Fernando: solo Termius |
| Panel Web PRO (`webpanel.sh`, 2,897 líneas) | **No incluido** — solo Termius |
| Revendedores / créditos / cupones / licencias | **No incluido** (sin sistema de llaves) |
| Hysteria / ZIVPN / SlowDNS / BadVPN / HCR / Stunnel / OpenVPN / Psiphon / SSLH | **No incluidos** (Stunnel solo stub, salvo TCP BBR) |
| Panel APK | **No incluido** (era una app aparte) |
| Licencia de pago / token de GitHub | **No hay** (panel propio, gratis) |

## Pruebas realizadas (sin tocar ningún VPS)

```bash
bash -n panel.sh install.sh core/*.sh   # limpio en todos
python3 -m py_compile core/ws_proxy.py  # OK
bash panel.sh --test < /dev/null       # abre el menú principal y sale (exit 0)
bash panel.sh --dry-run                 # crear 4 usuarios, uno por tipo:
                                        # users.db       -> normal1|2027-01-01|0|2|activo|normal
                                        # users_hwid.db  -> hwid1|2027-01-01|0|2|activo|hwid
                                        # users_token.db -> token1|2027-01-01|0|2|activo|token
                                        # users_demo.db  -> demo1|2026-12-02 23:06|0|2|activo|demo
                                        # (Demo: 45 minutos; los otros: 30 días)
                                        # Borrar token1 lo quita solo de
                                        # users_token.db, los otros 3 quedan.
                                        # Purga: 2 vencidos (normal + hwid)
                                        # eliminados, los 3 vivos quedan.
                                        # Migración: un users.db viejo con
                                        # 1 fila de cada tipo se parte en
                                        # 1 fila por archivo, y correrlo
                                        # otra vez no duplica nada.
                                        # install.sh: mismo resultado con
                                        # su bloque de migración.
```

Verificado además: el comando oficial de Xray
(`curl -4 -fsSL .../Xray-install/raw/main/install-release.sh`)
y el `sed User=nobody -> User=root` + `daemon-reload` están en
`core/xray.sh`, y la prueba `-format json` sigue ahí. Sin código
de Golbert, sin llaves ni tokens (verificado con grep).

Generación de HAProxy v3.2 (con `haproxy`/`systemctl`/`ss` simulados,
sin tocar el sistema): `generar_haproxy_cfg` produce el frontend
`multi_front` (80 + 443 ssl crt), `grpc_front` (10020), los backends
`grpc_router`, `ssh_ws`, `ssh_direct`, `vless_ws`, `vmess_ws`,
`trojan_ws`, `ss_ws`, `vless_xhttp`, `vmess_grpc`, `vless_grpc`,
`trojan_grpc` y los frontends extra 2082/8080, con `haproxy -c`
válido; la config se escribe a `.new` y solo se mueve si pasa la
validación. `instalar_ws_proxy` copia `core/ws_proxy.py` a
`/usr/local/bin/feerlicht-ws-proxy.py` y compila con
`python3 -m py_compile`; `core/sshws.sh install` crea
`ssh-ws.service`. Verificado además: `sincronizar_cert_haproxy`
tiene la prioridad LE → existente → autofirmado y el hook
`99-feerlicht-haproxy.sh`; la config Xray generada tiene las
secciones `log`/`dns`/`policy` del análisis; los generadores
`generar_link_vmess_tls/ntls/grpc`, `generar_link_vless_*` y
`generar_link_trojan_*` existen y se cargan con el panel.

## Limitaciones conocidas

1. **VLESS/VMess/Trojan no están probados con datos reales** en
   este Droplet: el panel crea la cuenta y el link, pero hay que
   probarlo en HTTP Injector / v2rayNG en WiFi primero, como se
   hizo con Trojan en Lupita (ruta correcta `/trojan-ws`, no
   `/whatever/trojan-ws`).
2. **TLS en 443:** HAProxy termina TLS en `multi_front` y reparte
   por payload a SSH o a Xray (WS/gRPC/XHTTP), pero el certificado
   tiene que ser para el dominio (SNI). Los links TLS de VLESS/
   VMess/Trojan se generan en v3.2, pero **no están probados con
   datos reales** todavía: hay que probarlos en WiFi primero, como
   se hizo con Trojan en Lupita.
3. **El tráfico por cuenta no se mide** en v3 (Golbert mostraba
   GB en el video): el panel muestra "no medido en v3". Para ver
   tráfico, usa `speedtest-cli` o el consumo del Droplet en el
   panel de DigitalOcean.
4. Si ya instalaste Golbert en este mismo Droplet, **no instales
   v3 encima sin desinstalar antes uno de los dos**: los dos
   pelean por los puertos 80/443 y por HAProxy. v3 es para un
   Droplet limpio, o para cuando ya no quieras pagar la licencia
   de Golbert.
