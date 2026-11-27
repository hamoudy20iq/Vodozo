#!/usr/bin/env python3
"""Vodozo local extraction server (runs inside Termux).

Listens on 127.0.0.1:8765 only (not reachable from other devices).
  GET /health            -> {"ok": true, "ytdlp": "<version>"}
  GET /info?url=...      -> {"title", "thumbnail", "duration", "uploader", "site"}
  GET /get?url=...&audio=0|1 -> the downloaded file (X-Filename header = url-encoded name)
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST, PORT = "127.0.0.1", 8765
CACHE = os.path.join(os.path.expanduser("~"), ".vodozo_cache")
HAS_FFMPEG = shutil.which("ffmpeg") is not None
YTDLP = [sys.executable, "-m", "yt_dlp"]


def run(args, timeout):
    return subprocess.run(YTDLP + args, capture_output=True, text=True, timeout=timeout)


def last_error(proc):
    lines = [l for l in (proc.stderr or "").strip().splitlines() if l.strip()]
    return lines[-1] if lines else "yt-dlp failed"


def valid_url(url):
    p = urllib.parse.urlparse(url)
    return p.scheme in ("http", "https") and bool(p.netloc)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("[vodozo] " + (fmt % args) + "\n")

    def send_json(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        try:
            u = urllib.parse.urlparse(self.path)
            q = urllib.parse.parse_qs(u.query)
            url = (q.get("url") or [""])[0]

            if u.path == "/health":
                ver = run(["--version"], 20).stdout.strip()
                return self.send_json(200, {"ok": True, "ytdlp": ver, "ffmpeg": HAS_FFMPEG})

            if u.path in ("/info", "/get") and not valid_url(url):
                return self.send_json(400, {"error": "رابط غير صالح"})

            if u.path == "/info":
                r = run(["-J", "--no-playlist", "--no-warnings", url], 90)
                if r.returncode != 0:
                    return self.send_json(502, {"error": last_error(r)})
                d = json.loads(r.stdout)
                return self.send_json(200, {
                    "title": d.get("title"),
                    "thumbnail": d.get("thumbnail"),
                    "duration": d.get("duration"),
                    "uploader": d.get("uploader"),
                    "site": d.get("extractor_key"),
                })

            if u.path == "/get":
                return self.handle_get(url, (q.get("audio") or ["0"])[0] == "1")

            self.send_json(404, {"error": "not found"})
        except subprocess.TimeoutExpired:
            self.send_json(504, {"error": "انتهت مهلة yt-dlp"})
        except (BrokenPipeError, ConnectionResetError):
            pass
        except Exception as e:  # noqa: BLE001
            try:
                self.send_json(500, {"error": str(e)})
            except Exception:  # noqa: BLE001
                pass

    def handle_get(self, url, audio):
        tmp = tempfile.mkdtemp(dir=CACHE)
        try:
            args = ["--no-playlist", "--no-warnings", "--windows-filenames",
                    "-o", os.path.join(tmp, "%(title).80s.%(ext)s")]
            if audio:
                if HAS_FFMPEG:
                    args += ["-f", "ba/b", "-x", "--audio-format", "mp3"]
                else:
                    args += ["-f", "ba[ext=m4a]/ba/b"]
            else:
                if HAS_FFMPEG:
                    args += ["-f", "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/b",
                             "--merge-output-format", "mp4"]
                else:
                    args += ["-f", "b[ext=mp4]/b"]

            r = run(args + [url], 1800)
            if r.returncode != 0:
                return self.send_json(502, {"error": last_error(r)})

            files = [f for f in os.listdir(tmp) if not f.endswith((".part", ".ytdl"))]
            if not files:
                return self.send_json(502, {"error": "ما انتج ملف"})
            name = max(files, key=lambda f: os.path.getsize(os.path.join(tmp, f)))
            path = os.path.join(tmp, name)

            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(os.path.getsize(path)))
            self.send_header("X-Filename", urllib.parse.quote(name))
            self.end_headers()
            with open(path, "rb") as f:
                shutil.copyfileobj(f, self.wfile, 1 << 16)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


def main():
    os.makedirs(CACHE, exist_ok=True)
    for old in os.listdir(CACHE):
        shutil.rmtree(os.path.join(CACHE, old), ignore_errors=True)
    try:
        ver = run(["--version"], 20).stdout.strip()
    except Exception:  # noqa: BLE001
        sys.exit("yt-dlp غير مثبت. نفّذ: bash setup_termux.sh")
    print(f"Vodozo server → http://{HOST}:{PORT}  (yt-dlp {ver}, ffmpeg={'yes' if HAS_FFMPEG else 'no'})")
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()
