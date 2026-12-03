#!/usr/bin/env python3
"""Proxy WebSocket: 101 -> SSH 127.0.0.1:22. Solo libreria estandar.
Handshake RFC6455 (Sec-WebSocket-Accept) si viene Sec-WebSocket-Key;
sin llave responde 101 simple (payload HTTP Custom).

Soporta payload doble estilo Venom (v3.6+):
  HEAD /cdn-cgi/trace ... Expect: 100-continue
  NIGX-RAY / HTTP/1.1 + X-Pass:...
Si detecta dos peticiones consecutivas responde 100 Continue a la
primera y procesa la segunda para el 101. Compatible con el payload
de Venom y con payloads normales de un solo request.

v3.5 (fix SSL/TLS Proxy + Custom Payload, 2026-12-03, Ohio y Ocean):
Despues del 101 el cliente (HTTP Injector) espera SSH CRUDO, no
frames WebSocket. El relevo es CRUDO en los dos sentidos (pipe).
v3.6 (ruta DARNIX + soporte NIGX-RAY): HAProxy detecta NIGX-RAY /
X-Pass y manda a este proxy. El binario /usr/bin/ssh-ws (si existe)
tiene prioridad; si no, se usa este Python."""
import base64, hashlib, os, socket, struct, sys, threading
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
# v3.2 (del analisis 04-sshws-proxy.txt): el proxy escucha en
# 127.0.0.1:10015,10080 (SSHWS_PORTS), pasa a SSH 127.0.0.1:22,
# buffer 65536, idle 600 s. El 101 responde "Server: cloudflare".
BIND_HOST = os.environ.get("SSHWS_BIND_HOST", "127.0.0.1")
SSH_HOST = os.environ.get("SSHWS_TARGET_HOST", "127.0.0.1")
SSH_PORT = int(os.environ.get("SSHWS_TARGET_PORT", "22"))
BUFFER_SIZE = 65536
IDLE_TIMEOUT = 600

def pipe(src, dst, first=b""):
    try:
        if first: dst.sendall(first)
        while True:
            d = src.recv(4096)
            if not d: break
            dst.sendall(d)
    except OSError: pass
    finally:
        try: dst.shutdown(socket.SHUT_WR)
        except OSError: pass

def send_ws_frame(sock, payload, opcode=0x82):
    """Solo para respuestas de control (pong 0x8A, close 0x88).
    v3.5: NUNCA se usa para los datos SSH (eso era el bug)."""
    h = bytearray([opcode])
    n = len(payload)
    if n < 126: h.append(n)
    elif n < 65536: h.append(126); h += struct.pack(">H", n)
    else: h.append(127); h += struct.pack(">Q", n)
    sock.sendall(bytes(h) + payload)

class Buf:
    def __init__(self, sock, initial=b""):
        self.sock = sock; self.buf = bytearray(initial)
    def read_exact(self, n):
        while len(self.buf) < n:
            c = self.sock.recv(4096)
            if not c: return None
            self.buf += c
        out = bytes(self.buf[:n]); del self.buf[:n]; return out

def _looks_like_ws_frame(chunk):
    """True si el chunk parece un frame WebSocket cliente->servidor:
    FIN + opcode 0/1/2/8/9/10, sin bits RSV, y con mascara (los
    frames del cliente siempre van enmascarados). Un banner crudo
    "SSH-..." empieza con 0x53 ('S') y no pasa este filtro; un
    paquete SSH binario tipico empieza con 0x00 y tampoco."""
    if len(chunk) < 2: return False
    b0, b1 = chunk[0], chunk[1]
    if (b0 & 0x70) != 0: return False
    if (b0 & 0x0F) not in (0x0, 0x1, 0x2, 0x8, 0x9, 0xA): return False
    if not (b1 & 0x80): return False
    return True

def _read_ws_frame(reader):
    """Lee un frame WebSocket de `reader` (Buf). Devuelve
    (opcode, payload desempaquetado) o (None, None) si se acabo."""
    head = reader.read_exact(2)
    if head is None: return None, None
    b0, b1 = head[0], head[1]
    opcode = b0 & 0x0F; masked = bool(b1 & 0x80); length = b1 & 0x7F
    if length == 126:
        ext = reader.read_exact(2)
        if ext is None: return None, None
        length = struct.unpack(">H", ext)[0]
    elif length == 127:
        ext = reader.read_exact(8)
        if ext is None: return None, None
        length = struct.unpack(">Q", ext)[0]
    mask = b""
    if masked:
        mask = reader.read_exact(4)
        if mask is None: return None, None
    payload = reader.read_exact(length) if length else b""
    if payload is None: return None, None
    if masked and payload:
        payload = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
    return opcode, payload

def _decode_initial_ssh(client):
    """Despues del 101, lee el primer dato del cliente y devuelve
    los bytes SSH limpios para pasar a sshd, o None si no llego
    nada en 5 s (el cliente espera el banner del servidor).
    - Crudo "SSH-...": se devuelve tal cual.
    - Frame WebSocket: se desempaqueta, se responde pong a los
      ping (0x9 -> 0x8A, unica excepcion con frames) y se busca
      "SSH-" en el payload; se devuelve solo desde ahi.
    - Cualquier otro dato: se busca "SSH-" y se corta lo anterior;
      si no hay "SSH-", se devuelve tal cual (fallback crudo)."""
    client.settimeout(5)
    try:
        first = client.recv(4096)
    except (socket.timeout, OSError):
        first = b""
    finally:
        try: client.settimeout(None)
        except OSError: pass
    if not first:
        return None
    if first.startswith(b"SSH-"):
        return first
    if not _looks_like_ws_frame(first):
        off = _find_ssh_offset(first)
        return first[off:] if off != -1 else first
    # Frames WebSocket: desempaquetar hasta encontrar el banner SSH.
    client.settimeout(5)
    payload_acc = bytearray()
    try:
        reader = Buf(client, initial=first)
        while True:
            try:
                opcode, payload = _read_ws_frame(reader)
            except (socket.timeout, OSError):
                break
            if opcode is None:
                break
            if opcode == 0x9:  # ping -> pong (frame de control)
                try: send_ws_frame(client, payload, opcode=0x8A)
                except OSError: break
                continue
            if opcode == 0x8:  # close
                break
            if opcode in (0x0, 0x1, 0x2):
                payload_acc += payload
                off = _find_ssh_offset(bytes(payload_acc))
                if off != -1:
                    return bytes(payload_acc[off:])
                if len(payload_acc) > 8192:
                    return bytes(payload_acc)
                continue
    finally:
        try: client.settimeout(None)
        except OSError: pass
    return bytes(payload_acc) if payload_acc else None

def handle(client, ssh_port=22):
    """Soporta payload normal y payload doble estilo Venom
    (HEAD /cdn-cgi/trace + NIGX-RAY + X-Pass).
    Si detecta doble petición responde 100 Continue a la primera
    y procesa la segunda como la real para el 101."""
    try:
        buf = b""
        while b"\r\n\r\n" not in buf:
            c = client.recv(4096)
            if not c: client.close(); return
            buf += c
            if len(buf) > 16384: client.close(); return

        # --- Soporte payload doble (Venom / NIGX-RAY) ---
        # Si después del primer \r\n\r\n hay otra petición HTTP
        # (típico HEAD + NIGX-RAY), respondemos 100 Continue y
        # usamos la segunda petición para el handshake.
        if b"\r\n\r\n" in buf:
            first_part, remaining = buf.split(b"\r\n\r\n", 1)
            remaining_stripped = remaining.lstrip(b"\r\n")
            is_double = (
                remaining_stripped.startswith((
                    b"NIGX-RAY", b"GET ", b"HEAD ", b"POST ",
                    b"PUT ", b"OPTIONS ", b"CONNECT "
                ))
                or b"NIGX-RAY" in remaining
                or b"X-Pass:" in remaining
            )
            if is_double:
                # Contestar el Expect: 100-continue de la primera petición
                try:
                    client.sendall(b"HTTP/1.1 100 Continue\r\n\r\n")
                except OSError:
                    pass
                buf = remaining
                # Asegurar que tenemos el final de headers de la segunda
                while b"\r\n\r\n" not in buf:
                    c = client.recv(4096)
                    if not c: break
                    buf += c
                    if len(buf) > 16384: break

        headers = {}
        for line in buf.decode("iso-8859-1", errors="ignore").split("\r\n")[1:]:
            if ":" in line:
                k, v = line.split(":", 1)
                headers[k.strip().lower()] = v.strip()

        ssh = socket.create_connection(("127.0.0.1", ssh_port), timeout=10)
        resp = (b"HTTP/1.1 101 Switching Protocols\r\n"
                b"Upgrade: websocket\r\nConnection: Upgrade\r\n"
                b"Server: cloudflare\r\n")
        key = headers.get("sec-websocket-key", "")
        if key:
            acc = base64.b64encode(hashlib.sha1((key + WS_GUID).encode()).digest()).decode()
            resp += ("Sec-WebSocket-Accept: " + acc + "\r\n").encode()
        proto = headers.get("sec-websocket-protocol", "")
        if proto:
            first = proto.split(",")[0].strip()
            if first:
                resp += ("Sec-WebSocket-Protocol: " + first + "\r\n").encode()
        resp += b"\r\n"
        client.sendall(resp)

        # Después del 101: relevo crudo (SSH banner limpio)
        first = _decode_initial_ssh(client)
        t1 = threading.Thread(target=pipe, args=(client, ssh, first or b""), daemon=True)
        t2 = threading.Thread(target=pipe, args=(ssh, client), daemon=True)
        t1.start(); t2.start(); t1.join(); t2.join()
    except OSError:
        pass
    finally:
        try: client.close()
        except OSError: pass


def main():
    """Escucha en todos los puertos de SSHWS_PORTS (def. 10015,10080).
    Si se pasa un puerto como argumento, usa solo ese."""
    if len(sys.argv) > 1:
        ports = [int(sys.argv[1])]
    else:
        ports = [int(x) for x in os.environ.get("SSHWS_PORTS", "10015,10080").split(",")
                 if x.strip().isdigit()] or [10015, 10080]
    if len(ports) == 1:
        serve_port(ports[0])
        return
    threads = []
    for port in ports:
        t = threading.Thread(target=serve_port, args=(port,), daemon=True)
        t.start(); threads.append(t)
    for t in threads:
        t.join()

# --- Nombres estilo Golbert (helpers propios, misma logica v1.4/v2) ---------
def tune_sock(s):
    """Ajusta un socket: sin retardo Nagle, keepalive, buffer grande."""
    try:
        s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 65536)
    except OSError:
        pass
    return s

def close_quiet(*socks):
    for s in socks:
        try:
            s.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        try:
            s.close()
        except OSError:
            pass

def _extract_ws_key(raw):
    """_extract_ws_key(<bytes del header HTTP>) -> valor Sec-WebSocket-Key o ''."""
    try:
        text = raw.decode("iso-8859-1", errors="ignore")
    except Exception:
        return ""
    for line in text.split("\r\n"):
        if line.lower().startswith("sec-websocket-key:"):
            return line.split(":", 1)[1].strip()
    return ""

def _build_handshake_response(ws_key):
    """_build_handshake_response(key) -> bytes del 101 con Sec-WebSocket-Accept."""
    acc = base64.b64encode(hashlib.sha1((ws_key + WS_GUID).encode()).digest()).decode()
    return (b"HTTP/1.1 101 Switching Protocols\r\n"
            b"Upgrade: websocket\r\nConnection: Upgrade\r\n"
            b"Server: cloudflare\r\n"
            b"Sec-WebSocket-Accept: " + acc.encode() + b"\r\n\r\n")

def _looks_like_http(chunk):
    """True si el chunk parece una peticion HTTP (no SSH crudo)."""
    if not chunk or chunk.startswith(b"SSH-"):
        return False
    first = chunk.lstrip(b"\r\n")[:128]
    if not first or first.startswith(b"SSH-"):
        return False
    return b"HTTP/" in first or first.startswith(
        (b"GET ", b"POST ", b"CONNECT ", b"PUT ", b"HEAD ", b"OPTIONS ",
         b"PATCH ", b"MKCOL ", b"DELETE "))

def _find_ssh_offset(buf):
    """_find_ssh_offset(<bytes>) -> indice donde empieza 'SSH-' o -1."""
    return buf.find(b"SSH-")

def relay(client, target, initial=b"", direct_ssh=False):
    """relay(cliente, destino): copia en ambos sentidos hasta cerrar.
    v3.5: relevo CRUDO (estilo Golbert). Si `initial` trae un
    banner SSH, se corta lo anterior a "SSH-" antes de pasarlo;
    si `direct_ssh` es True, se pasa tal cual."""
    if initial and not direct_ssh:
        off = _find_ssh_offset(initial)
        if off != -1:
            initial = initial[off:]
    t1 = threading.Thread(target=pipe, args=(client, target, initial), daemon=True)
    t2 = threading.Thread(target=pipe, args=(target, client), daemon=True)
    t1.start(); t2.start(); t1.join(); t2.join()
    close_quiet(client, target)

def serve_port(port):
    """serve_port(puerto): escucha en 127.0.0.1:puerto y atiende con handle()."""
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind((BIND_HOST, port)); srv.listen(50)
    while True:
        c, _ = srv.accept()
        tune_sock(c)
        threading.Thread(target=handle, args=(c,), daemon=True).start()


if __name__ == "__main__":
    main()
