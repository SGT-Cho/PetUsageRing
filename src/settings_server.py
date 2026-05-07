#!/usr/bin/env python3
import argparse
import json
import locale
import os
import secrets
import subprocess
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse


DEFAULT_SETTINGS = {
    "version": 1,
    "language": "auto",
    "colors": {
        "primary": "#3CEBBD",
        "secondary": "#56B2FF",
        "warning": "#FF4238",
        "caution": "#FFAE33",
        "track": "#FFFFFF",
        "readoutText": "#FFFFFF",
        "outerReadoutBackground": "#0D181E",
        "innerReadoutBackground": "#0F1624",
    },
    "opacity": {
        "primary": 0.67,
        "secondary": 0.63,
        "warning": 0.73,
        "track": 0.09,
        "readout": 0.71,
        "readoutText": 0.94,
    },
    "text": {"fontSize": 10.5, "lineHeight": 13},
    "layout": {"ringGap": 22},
    "behavior": {"alwaysShowRings": False, "hoverRange": 24, "fadeInMs": 120, "fadeOutMs": 180},
}


def normalize_hex(value, fallback):
    if value is None:
        return fallback
    text = str(value).strip()
    if text.startswith("#"):
        text = text[1:]
    if len(text) == 3:
        text = "".join(ch * 2 for ch in text)
    if len(text) != 6:
        return fallback
    try:
        int(text, 16)
    except ValueError:
        return fallback
    return "#" + text.upper()


def normalize_number(value, fallback, minimum, maximum):
    try:
        number = float(value)
    except (TypeError, ValueError):
        number = fallback
    return round(max(minimum, min(maximum, number)), 3)


def normalize_language(value):
    language = "auto" if value is None else str(value).strip().lower()
    return language if language in {"auto", "ko", "en", "ja", "zh"} else "auto"


def normalize_bool(value, fallback):
    if value is None:
        return fallback
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return bool(value)
    text = str(value).strip().lower()
    if text in {"1", "true", "yes", "on"}:
        return True
    if text in {"0", "false", "no", "off"}:
        return False
    return fallback


def get_nested(source, *keys):
    node = source if isinstance(source, dict) else {}
    for key in keys:
        if not isinstance(node, dict):
            return None
        node = node.get(key)
    return node


def normalize_settings(source):
    source = source if isinstance(source, dict) else {}
    return {
        "version": 1,
        "language": normalize_language(source.get("language")),
        "colors": {
            "primary": normalize_hex(get_nested(source, "colors", "primary"), "#3CEBBD"),
            "secondary": normalize_hex(get_nested(source, "colors", "secondary"), "#56B2FF"),
            "warning": normalize_hex(get_nested(source, "colors", "warning"), "#FF4238"),
            "caution": normalize_hex(get_nested(source, "colors", "caution"), "#FFAE33"),
            "track": normalize_hex(get_nested(source, "colors", "track"), "#FFFFFF"),
            "readoutText": normalize_hex(get_nested(source, "colors", "readoutText"), "#FFFFFF"),
            "outerReadoutBackground": normalize_hex(
                get_nested(source, "colors", "outerReadoutBackground"), "#0D181E"
            ),
            "innerReadoutBackground": normalize_hex(
                get_nested(source, "colors", "innerReadoutBackground"), "#0F1624"
            ),
        },
        "opacity": {
            "primary": normalize_number(get_nested(source, "opacity", "primary"), 0.67, 0, 1),
            "secondary": normalize_number(get_nested(source, "opacity", "secondary"), 0.63, 0, 1),
            "warning": normalize_number(get_nested(source, "opacity", "warning"), 0.73, 0, 1),
            "track": normalize_number(get_nested(source, "opacity", "track"), 0.09, 0, 1),
            "readout": normalize_number(get_nested(source, "opacity", "readout"), 0.71, 0, 1),
            "readoutText": normalize_number(get_nested(source, "opacity", "readoutText"), 0.94, 0, 1),
        },
        "text": {
            "fontSize": normalize_number(get_nested(source, "text", "fontSize"), 10.5, 8, 24),
            "lineHeight": normalize_number(get_nested(source, "text", "lineHeight"), 13, 10, 32),
        },
        "layout": {
            "ringGap": normalize_number(get_nested(source, "layout", "ringGap"), 22, 0, 96),
        },
        "behavior": {
            "alwaysShowRings": normalize_bool(get_nested(source, "behavior", "alwaysShowRings"), False),
            "hoverRange": normalize_number(get_nested(source, "behavior", "hoverRange"), 24, 0, 96),
            "fadeInMs": normalize_number(get_nested(source, "behavior", "fadeInMs"), 120, 0, 1000),
            "fadeOutMs": normalize_number(get_nested(source, "behavior", "fadeOutMs"), 180, 0, 1000),
        },
    }


def system_language():
    candidates = [
        locale.getlocale()[0] or "",
        os.environ.get("LANG", ""),
        os.environ.get("LC_ALL", ""),
    ]
    joined = " ".join(candidates).lower()
    if "ko" in joined:
        return "ko"
    if "ja" in joined:
        return "ja"
    if "zh" in joined:
        return "zh"
    return "en"


def read_json(path, fallback):
    try:
        return json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, json.JSONDecodeError):
        return fallback


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def ensure_settings(settings_path, defaults_path):
    if settings_path.exists():
        return
    settings_path.parent.mkdir(parents=True, exist_ok=True)
    if defaults_path.exists():
        settings_path.write_text(defaults_path.read_text(encoding="utf-8-sig"), encoding="utf-8")
    else:
        write_json(settings_path, DEFAULT_SETTINGS)


class SettingsServer(ThreadingHTTPServer):
    def __init__(self, address, handler, project_root, settings_path, token):
        super().__init__(address, handler)
        self.project_root = project_root
        self.settings_path = settings_path
        self.defaults_path = project_root / "settings.defaults.json"
        self.index_path = project_root / "settings" / "index.html"
        self.token = token
        self.deadline = time.monotonic() + 20 * 60


class Handler(BaseHTTPRequestHandler):
    server: SettingsServer

    def log_message(self, fmt, *args):
        return

    def do_OPTIONS(self):
        self.send_response(204)
        self.end_headers()

    def do_GET(self):
        path = urlparse(self.path).path.rstrip("/") or "/"
        self.server.deadline = time.monotonic() + self.timeout_seconds()
        if path in {"/", "/index.html"}:
            return self.write_text(self.server.index_path.read_text(encoding="utf-8-sig"), "text/html; charset=utf-8")
        if path.startswith("/api/") and not self.has_valid_token():
            return self.write_text("Forbidden: invalid dashboard session token.", "text/plain; charset=utf-8", 403)
        if path == "/api/settings":
            ensure_settings(self.server.settings_path, self.server.defaults_path)
            settings = normalize_settings(read_json(self.server.settings_path, DEFAULT_SETTINGS))
            return self.write_json(
                {
                    "settings": settings,
                    "settingsPath": str(self.server.settings_path),
                    "systemLanguage": system_language(),
                }
            )
        if path == "/api/defaults":
            defaults = normalize_settings(read_json(self.server.defaults_path, DEFAULT_SETTINGS))
            return self.write_json(defaults)
        return self.write_text("Not found", "text/plain; charset=utf-8", 404)

    def do_POST(self):
        path = urlparse(self.path).path.rstrip("/") or "/"
        self.server.deadline = time.monotonic() + self.timeout_seconds()
        if path.startswith("/api/") and not self.has_valid_token():
            return self.write_text("Forbidden: invalid dashboard session token.", "text/plain; charset=utf-8", 403)
        if path != "/api/settings":
            return self.write_text("Not found", "text/plain; charset=utf-8", 404)
        try:
            length = int(self.headers.get("Content-Length", "0"))
            payload = json.loads(self.rfile.read(length).decode("utf-8"))
        except (ValueError, json.JSONDecodeError):
            return self.write_text("Invalid JSON.", "text/plain; charset=utf-8", 400)
        settings = normalize_settings(payload)
        write_json(self.server.settings_path, settings)
        return self.write_json(
            {
                "settings": settings,
                "settingsPath": str(self.server.settings_path),
                "systemLanguage": system_language(),
            }
        )

    def has_valid_token(self):
        query = parse_qs(urlparse(self.path).query)
        query_token = query.get("token", [""])[0]
        header_token = self.headers.get("X-Codex-Pet-Settings-Token", "")
        return bool(self.server.token) and self.server.token in {query_token, header_token}

    def timeout_seconds(self):
        try:
            return max(1, int(getattr(self.server, "timeout_minutes", 20))) * 60
        except ValueError:
            return 20 * 60

    def write_json(self, value, status=200):
        body = json.dumps(value, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def write_text(self, text, content_type, status=200):
        body = text.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def bind_server(start_port, project_root, settings_path, token):
    for port in range(start_port, start_port + 30):
        try:
            return SettingsServer(("127.0.0.1", port), Handler, project_root, settings_path, token)
        except OSError:
            continue
    raise RuntimeError(f"Could not bind 127.0.0.1:{start_port}-{start_port + 29}")


def parse_args():
    parser = argparse.ArgumentParser(description="Codex Pet Limit Rings local dashboard")
    parser.add_argument("--project-root", required=True)
    parser.add_argument("--settings-path", required=True)
    parser.add_argument("--port", type=int, default=8797)
    parser.add_argument("--timeout-minutes", type=int, default=20)
    parser.add_argument("--no-open", action="store_true")
    return parser.parse_args()


def main():
    args = parse_args()
    project_root = Path(args.project_root).expanduser().resolve()
    settings_path = Path(args.settings_path).expanduser().resolve()
    index_path = project_root / "settings" / "index.html"
    if not index_path.exists():
        raise SystemExit(f"Missing dashboard page: {index_path}")
    ensure_settings(settings_path, project_root / "settings.defaults.json")

    token = secrets.token_urlsafe(32)
    server = bind_server(args.port, project_root, settings_path, token)
    server.timeout_minutes = max(1, args.timeout_minutes)
    server.deadline = time.monotonic() + server.timeout_minutes * 60
    server.timeout = 0.5
    url = f"http://127.0.0.1:{server.server_port}/?token={token}&v={int(time.time())}"
    print(f"Dashboard: {url}")
    print(f"Settings file: {settings_path}")
    print(f"The server will stop after {server.timeout_minutes} minute(s) of inactivity.")
    sys.stdout.flush()

    if not args.no_open:
        subprocess.Popen(["/usr/bin/open", url])

    while time.monotonic() < server.deadline:
        server.handle_request()
    server.server_close()


if __name__ == "__main__":
    main()
