#!/usr/bin/env bash
set -euo pipefail

if [[ "$(id -u)" -ne 0 ]]; then
  echo "ОШИБКА: запусти скрипт от root: bash install-native-api.sh" >&2
  exit 1
fi

IP="208.123.185.184"
PORT="18766"
APP_DIR="/opt/menntalist-connect-native-api"
SECRET_DIR="/etc/menntalist-connect-native-api"
PANEL_DIR="/opt/menntalist-connect/panel"
SERVICE="menntalist-connect-native-api.service"

for cmd in python3 openssl systemctl ss curl; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ОШИБКА: не найдена команда $cmd" >&2; exit 1; }
done

if [[ ! -s "$PANEL_DIR/token" ]]; then
  echo "ОШИБКА: не найден токен существующей панели: $PANEL_DIR/token" >&2
  exit 1
fi

if ! systemctl is-active --quiet menntalist-connect-panel.service; then
  echo "ОШИБКА: существующая служба MENNTALIST Connect не активна. Ничего не менял." >&2
  exit 1
fi

if ss -lnt | grep -qE ":${PORT}[[:space:]]" && ! systemctl is-active --quiet "$SERVICE"; then
  echo "ОШИБКА: порт ${PORT} уже занят другой службой. Ничего не менял." >&2
  exit 1
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="/opt/menntalist-connect/backups/native-api-install-${STAMP}"
mkdir -p "$BACKUP"
if [[ -d "$APP_DIR" ]]; then cp -a "$APP_DIR" "$BACKUP/app"; fi
if [[ -d "$SECRET_DIR" ]]; then cp -a "$SECRET_DIR" "$BACKUP/secrets"; fi
if [[ -f "/etc/systemd/system/$SERVICE" ]]; then cp -a "/etc/systemd/system/$SERVICE" "$BACKUP/$SERVICE"; fi

install -d -o root -g root -m 0755 "$APP_DIR"
install -d -o root -g root -m 0700 "$SECRET_DIR"

cat > "$APP_DIR/server.py" <<'PY'
#!/usr/bin/env python3
import base64
import hmac
import json
import os
import secrets
import ssl
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen, build_opener, ProxyHandler

IP = "208.123.185.184"
PORT = 18766
PANEL_URL = "http://127.0.0.1:18765"
PANEL_TOKEN_FILE = Path("/opt/menntalist-connect/panel/token")
PANEL_STATE_FILE = Path("/opt/menntalist-connect/panel/state.json")
PANEL_OPENER = build_opener(ProxyHandler({}))
SECRET_DIR = Path("/etc/menntalist-connect-native-api")
PAIR_FILE = SECRET_DIR / "pairing-code"
DEVICE_FILE = SECRET_DIR / "device-token"
CERT_FILE = SECRET_DIR / "server.crt"
KEY_FILE = SECRET_DIR / "server.key"
PAIR_LOCK = threading.Lock()
ATTEMPTS = {}


def read_secret(path):
    return path.read_text(encoding="utf-8").strip()


def write_secret(path, value):
    temp = path.with_suffix(path.suffix + ".tmp")
    fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        handle.write(value + "\n")
        handle.flush()
        os.fsync(handle.fileno())
    os.replace(temp, path)
    os.chmod(path, 0o600)


def json_bytes(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def panel_request(path, method="GET", body=None):
    panel_token = read_secret(PANEL_TOKEN_FILE)
    basic = base64.b64encode(("admin:" + panel_token).encode("utf-8")).decode("ascii")
    headers = {
        "Host": "127.0.0.1:18765",
        "Authorization": "Basic " + basic,
        "Accept": "application/json",
        "Cache-Control": "no-store",
    }
    if method == "POST":
        headers.update({
            "Origin": "http://127.0.0.1:18765",
            "X-Panel-Action": "1",
            "Content-Type": "application/json",
        })
    request = Request(PANEL_URL + path, data=body, headers=headers, method=method)
    try:
        with PANEL_OPENER.open(request, timeout=12) as response:
            return response.status, response.read(65536)
    except HTTPError as exc:
        return exc.code, exc.read(65536)
    except (URLError, TimeoutError, OSError) as exc:
        return 503, json_bytes({"error": "Не удалось связаться с локальной панелью: " + type(exc).__name__})


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_args):
        # Do not log request bodies, pairing codes, or bearer tokens.
        pass

    def send_data(self, status, body, content_type="application/json; charset=utf-8"):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Connection", "close")
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass
        self.close_connection = True

    def send_json(self, status, value):
        self.send_data(status, json_bytes(value))

    def host_allowed(self):
        return self.headers.get("Host", "") in {
            f"{IP}:{PORT}", f"127.0.0.1:{PORT}", f"localhost:{PORT}"
        }

    def read_body(self, limit=8192):
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            raise ValueError("Некорректный Content-Length")
        if length <= 0 or length > limit:
            raise ValueError("Недопустимый размер запроса")
        raw = self.rfile.read(length)
        return json.loads(raw.decode("utf-8"))

    def authenticated(self):
        try:
            header = self.headers.get("Authorization", "")
            if not header.startswith("Bearer ") or not DEVICE_FILE.is_file():
                return False
            expected = read_secret(DEVICE_FILE)
            supplied = header[7:].strip()
            return bool(expected) and hmac.compare_digest(supplied.encode(), expected.encode())
        except Exception:
            return False

    def rate_limited(self):
        import time
        now = time.time()
        ip = self.client_address[0]
        entries = [stamp for stamp in ATTEMPTS.get(ip, []) if now - stamp < 60]
        if len(entries) >= 8:
            ATTEMPTS[ip] = entries
            return True
        entries.append(now)
        ATTEMPTS[ip] = entries
        return False

    def do_GET(self):
        if not self.host_allowed():
            self.send_json(421, {"error": "Неверный Host"})
            return
        if self.path == "/api/ping":
            self.send_json(200, {"ok": True, "service": "MENNTALIST Connect Native API", "paired": DEVICE_FILE.is_file()})
            return
        if self.path == "/api/state":
            if not self.authenticated():
                self.send_json(401, {"error": "Устройство не авторизовано. Выполни привязку заново."})
                return
            status, body = panel_request("/state", "GET")
            # Some UI-only server builds store VK-auth status in state.json even
            # when the older snapshot() response does not expose those fields.
            if status == 200:
                try:
                    snapshot = json.loads(body.decode("utf-8"))
                    if isinstance(snapshot, dict) and PANEL_STATE_FILE.is_file():
                        saved = json.loads(PANEL_STATE_FILE.read_text(encoding="utf-8"))
                        if isinstance(saved, dict):
                            for key in ("vk_auth", "vk_auth_at", "vk_auth_checking"):
                                if key in saved:
                                    snapshot[key] = saved[key]
                            body = json_bytes(snapshot)
                except Exception:
                    pass
            self.send_data(status, body)
            return
        self.send_json(404, {"error": "Маршрут не найден"})

    def do_POST(self):
        if not self.host_allowed():
            self.send_json(421, {"error": "Неверный Host"})
            return
        if self.path == "/api/pair":
            if self.rate_limited():
                self.send_json(429, {"error": "Слишком много попыток. Подожди минуту."})
                return
            try:
                payload = self.read_body()
                supplied = payload.get("code") if isinstance(payload, dict) else None
                if not isinstance(supplied, str):
                    raise ValueError("Не указан код привязки")
                with PAIR_LOCK:
                    if DEVICE_FILE.exists():
                        self.send_json(409, {"error": "Устройство уже привязано. Для новой привязки выполни menntalist-connect-pair на VPS."})
                        return
                    if not PAIR_FILE.is_file():
                        self.send_json(409, {"error": "Код привязки не выпущен. Выполни menntalist-connect-pair на VPS."})
                        return
                    expected = read_secret(PAIR_FILE)
                    if not hmac.compare_digest(supplied.encode(), expected.encode()):
                        self.send_json(401, {"error": "Неверный одноразовый код привязки."})
                        return
                    token = secrets.token_urlsafe(48)
                    write_secret(DEVICE_FILE, token)
                    PAIR_FILE.unlink(missing_ok=True)
                self.send_json(200, {"token": token, "paired": True})
            except (ValueError, json.JSONDecodeError) as exc:
                self.send_json(400, {"error": str(exc)})
            return

        if self.path == "/api/action":
            if not self.authenticated():
                self.send_json(401, {"error": "Устройство не авторизовано."})
                return
            try:
                payload = self.read_body()
                if not isinstance(payload, dict):
                    raise ValueError("Некорректная команда")
                kind = payload.get("action")
                if kind == "arm":
                    # Native app has one fixed source: My Password X -> Inject.
                    # The old panel's public-use acknowledgement is supplied here;
                    # no checkbox or DEMO source is exposed in the iOS app.
                    payload["source"] = "inject"
                    payload["public_confirm"] = True
                elif kind not in ("stop", "restore"):
                    raise ValueError("Неизвестная команда")
                status, body = panel_request("/action", "POST", json_bytes(payload))
                self.send_data(status, body)
            except (ValueError, json.JSONDecodeError) as exc:
                self.send_json(400, {"error": str(exc)})
            return

        self.send_json(404, {"error": "Маршрут не найден"})

    def do_PUT(self):
        self.send_json(405, {"error": "Метод не поддерживается"})

    def do_DELETE(self):
        self.send_json(405, {"error": "Метод не поддерживается"})


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True


if __name__ == "__main__":
    if not PANEL_TOKEN_FILE.is_file() or not CERT_FILE.is_file() or not KEY_FILE.is_file():
        raise SystemExit("Native API configuration is incomplete")
    server = Server(("0.0.0.0", PORT), Handler)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(certfile=str(CERT_FILE), keyfile=str(KEY_FILE))
    server.socket = context.wrap_socket(server.socket, server_side=True)
    server.serve_forever()
PY
chmod 0755 "$APP_DIR/server.py"

if [[ ! -s "$SECRET_DIR/server.crt" || ! -s "$SECRET_DIR/server.key" ]]; then
  openssl req -x509 -nodes -newkey rsa:3072 -sha256 -days 3650 \
    -keyout "$SECRET_DIR/server.key" \
    -out "$SECRET_DIR/server.crt" \
    -subj "/CN=$IP" \
    -addext "subjectAltName=IP:$IP" \
    -addext "extendedKeyUsage=serverAuth"
fi
chmod 0600 "$SECRET_DIR/server.key"
chmod 0644 "$SECRET_DIR/server.crt"

if [[ ! -s "$SECRET_DIR/device-token" && ! -s "$SECRET_DIR/pairing-code" ]]; then
  python3 - <<'PY' > "$SECRET_DIR/pairing-code"
import secrets
print(secrets.token_urlsafe(32))
PY
  chmod 0600 "$SECRET_DIR/pairing-code"
fi

cat > "/etc/systemd/system/$SERVICE" <<EOF
[Unit]
Description=MENNTALIST Connect Native API (direct IP TLS)
After=network-online.target menntalist-connect-panel.service
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 $APP_DIR/server.py
Restart=on-failure
RestartSec=3
User=root
Group=root
UMask=0077
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
ReadOnlyPaths=$PANEL_DIR
ReadWritePaths=$SECRET_DIR

[Install]
WantedBy=multi-user.target
EOF
chmod 0644 "/etc/systemd/system/$SERVICE"

cat > /usr/local/sbin/menntalist-connect-pair <<'PAIR'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$(id -u)" -ne 0 ]]; then echo "Запусти от root." >&2; exit 1; fi
D=/etc/menntalist-connect-native-api
install -d -o root -g root -m 0700 "$D"
rm -f "$D/device-token" "$D/pairing-code"
python3 - <<'PY' > "$D/pairing-code"
import secrets
print(secrets.token_urlsafe(32))
PY
chmod 0600 "$D/pairing-code"
echo "НОВЫЙ ОДНОРАЗОВЫЙ КОД ПРИВЯЗКИ:"
cat "$D/pairing-code"
echo "Старый токен устройства отозван. Введи этот код в MENNTALIST Connect Native."
PAIR
chmod 0700 /usr/local/sbin/menntalist-connect-pair

if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  ufw allow "$PORT/tcp" >/dev/null
fi

systemctl daemon-reload
systemctl enable "$SERVICE" >/dev/null
systemctl restart "$SERVICE"
sleep 2
systemctl is-active --quiet "$SERVICE" || {
  echo "ОШИБКА: API-служба не запустилась. Логи:" >&2
  journalctl -u "$SERVICE" -n 40 --no-pager >&2
  exit 1
}

curl -kfsS -H "Host: 127.0.0.1:$PORT" "https://127.0.0.1:$PORT/api/ping" >/dev/null

FINGERPRINT="$(openssl x509 -in "$SECRET_DIR/server.crt" -noout -fingerprint -sha256 | cut -d= -f2)"

echo
echo "============================================================"
echo "MENNTALIST_NATIVE_API_READY"
echo "============================================================"
echo "Адрес приложения: https://$IP:$PORT"
echo "Сертификат SHA-256 (сверить в приложении):"
echo "$FINGERPRINT"
if [[ -s "$SECRET_DIR/pairing-code" ]]; then
  echo
echo "ОДНОРАЗОВЫЙ КОД ПРИВЯЗКИ (введи в приложении):"
  cat "$SECRET_DIR/pairing-code"
else
  echo
echo "Устройство уже привязано. Для новой привязки выполни: menntalist-connect-pair"
fi
echo
echo "Порт: $PORT/tcp"
echo "Nginx, Certbot, домены, panel.py, worker.py, Chromium, Noteify и VPN не изменялись."
echo "Резервная копия файлов API: $BACKUP"
echo "Если подключение с телефона не проходит, проверь внешний firewall VPS: разреши TCP $PORT."
echo "============================================================"
