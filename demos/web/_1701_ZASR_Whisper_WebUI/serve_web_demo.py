# -*- coding: utf-8 -*-
"""zASR-Whisper WebUI demo server.

Serves a responsive single-page app and proxies transcription requests to the
LingoFuse HTTP Bridge (POST /ASR/asr.transcribe), which forwards them to the
resident zASR-Whisper service on ipc:asr.

Chain:
  browser / phone -> this server -> LingoFuse HTTP Bridge -> App ASR (ipc:asr)

The server uses only the Python standard library. Uploaded audio is written to
<out_dir>/uploads with a sanitized file name and passed to the local service as
an absolute path; it is never sent to any external server.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[2]
MAX_UPLOAD_BYTES = 128 * 1024 * 1024
SAMPLES = {"en.mp3": "en", "zh.mp3": "zh"}


def _resolve_out_dir(explicit: str | None) -> Path:
    if explicit:
        return Path(explicit).resolve()
    cfg_path = REPO_ROOT / "config" / "service.json"
    out_dir = "${ASR_LAB_ROOT}/out"
    try:
        cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
        out_dir = str(cfg.get("out_dir") or out_dir)
    except Exception:
        pass
    lab_root = os.environ.get("ASR_LAB_ROOT") or str(REPO_ROOT / "data")
    out_dir = out_dir.replace("${ASR_LAB_ROOT}", lab_root).replace("${REPO_ROOT}", str(REPO_ROOT))
    if not os.path.isabs(out_dir):
        out_dir = str(REPO_ROOT / out_dir)
    return Path(out_dir).resolve()


def _safe_upload_name(raw: str) -> str:
    base = os.path.basename(urllib.parse.unquote(raw or "")).strip()
    base = re.sub(r"[^A-Za-z0-9._-]+", "_", base)
    if not base or base.startswith("."):
        base = "upload.wav"
    if len(base) > 120:
        stem, ext = os.path.splitext(base)
        base = stem[: 110 - len(ext)] + ext
    return base


class DemoHandler(BaseHTTPRequestHandler):
    server_version = "zASR-Whisper-WebUI/1.0"
    bridge_url = "http://127.0.0.1:8082"
    out_dir = Path(".")

    def log_message(self, fmt: str, *args) -> None:
        sys.stderr.write("[web] " + (fmt % args) + "\n")

    def _json(self, code: int, obj: dict) -> None:
        data = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _read_json(self) -> dict:
        length = int(self.headers.get("Content-Length") or "0")
        if length <= 0 or length > 1024 * 1024:
            raise ValueError("Request body is empty or too large")
        obj = json.loads(self.rfile.read(length).decode("utf-8"))
        if not isinstance(obj, dict):
            raise ValueError("Request body must be a JSON object")
        return obj

    def _bridge_post(self, api: str, payload: dict, timeout: float = 330.0) -> tuple[int, dict]:
        url = self.bridge_url.rstrip("/") + "/ASR/" + api
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        req = urllib.request.Request(url, data=body, method="POST", headers={"Content-Type": "application/json; charset=utf-8"})
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                text = resp.read().decode("utf-8", errors="replace")
                try:
                    return resp.status, json.loads(text)
                except Exception:
                    return resp.status, {"ok": False, "error": {"code": "BAD_BRIDGE_RESPONSE", "message": text[:500]}}
        except urllib.error.HTTPError as exc:
            text = exc.read().decode("utf-8", errors="replace")
            try:
                obj = json.loads(text)
            except Exception:
                obj = {"ok": False, "error": {"code": "BRIDGE_HTTP_%s" % exc.code, "message": text[:500]}}
            return exc.code, obj
        except Exception as exc:
            return 502, {
                "ok": False,
                "error": {
                    "code": "BRIDGE_UNREACHABLE",
                    "message": "LingoFuse HTTP Bridge is not running or unreachable: %s" % exc,
                },
            }

    def do_GET(self) -> None:  # noqa: N802
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path in ("/", "/index.html"):
            data = (HERE / "index.html").read_bytes()
            self.send_response(HTTPStatus.OK)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(data)
            return
        if parsed.path == "/api/health":
            code, obj = self._bridge_post("asr.ping", {}, timeout=4.0)
            ok = code == 200 and bool(obj.get("ok"))
            self._json(HTTPStatus.OK, {
                "ok": ok,
                "bridge": self.bridge_url,
                "bridge_http": code,
                "bridge_response": obj,
                "out_dir": str(self.out_dir),
            })
            return
        self._json(HTTPStatus.NOT_FOUND, {"ok": False, "error": {"code": "NOT_FOUND", "message": parsed.path}})

    def do_POST(self) -> None:  # noqa: N802
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path == "/api/transcribe":
            self._transcribe_upload(parsed)
            return
        if parsed.path == "/api/sample":
            self._transcribe_sample()
            return
        self._json(HTTPStatus.NOT_FOUND, {"ok": False, "error": {"code": "NOT_FOUND", "message": parsed.path}})

    def _call_transcribe(self, audio_path: str, language: str, use_itn: bool, model: str) -> None:
        payload = {
            "audio_path": audio_path,
            "language": language or "auto",
            "use_itn": bool(use_itn),
            "model": model or "whisper-large-v3-turbo",
        }
        code, obj = self._bridge_post("asr.transcribe", payload)
        if not (code == 200 and obj.get("ok")):
            err = obj.get("error")
            if not isinstance(err, dict):
                err = {"code": "TRANSCRIBE_FAILED", "message": str(obj)[:500]}
            self._json(HTTPStatus.BAD_GATEWAY, {"ok": False, "error": err, "raw": obj})
            return
        data = obj.get("data") or {}
        data = dict(data)
        data["audio_name"] = os.path.basename(audio_path)
        self._json(HTTPStatus.OK, {"ok": True, "data": data})

    def _transcribe_sample(self) -> None:
        try:
            body = self._read_json()
        except Exception as exc:
            self._json(HTTPStatus.BAD_REQUEST, {"ok": False, "error": {"code": "BAD_REQUEST", "message": str(exc)}})
            return
        name = str(body.get("name") or "").strip()
        if name not in SAMPLES:
            self._json(HTTPStatus.BAD_REQUEST, {"ok": False, "error": {"code": "BAD_SAMPLE", "message": "unknown sample"}})
            return
        path = (REPO_ROOT / "samples" / name).resolve()
        if not path.is_file():
            self._json(HTTPStatus.NOT_FOUND, {"ok": False, "error": {"code": "SAMPLE_MISSING", "message": "sample file not found"}})
            return
        language = str(body.get("language") or SAMPLES[name]).strip().lower()
        use_itn = body.get("use_itn", True)
        if isinstance(use_itn, str):
            use_itn = use_itn.strip().lower() not in ("0", "false", "no", "off", "")
        model = str(body.get("model") or "whisper-large-v3-turbo").strip()
        self._call_transcribe(str(path), language, bool(use_itn), model)

    def _transcribe_upload(self, parsed: urllib.parse.ParseResult) -> None:
        try:
            length = int(self.headers.get("Content-Length") or "0")
        except Exception:
            length = 0
        if length <= 0:
            self._json(HTTPStatus.BAD_REQUEST, {"ok": False, "error": {"code": "AUDIO_EMPTY", "message": "No audio bytes were uploaded"}})
            return
        if length > MAX_UPLOAD_BYTES:
            self._json(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, {
                "ok": False,
                "error": {"code": "AUDIO_TOO_LARGE", "message": "Upload is larger than 128 MB"},
            })
            return
        qs = urllib.parse.parse_qs(parsed.query)
        language = (qs.get("language") or ["auto"])[0].strip().lower()
        use_itn = (qs.get("use_itn") or ["1"])[0].strip().lower() not in ("0", "false", "no", "off", "")
        model = (qs.get("model") or ["whisper-large-v3-turbo"])[0].strip()
        name = _safe_upload_name(self.headers.get("X-Filename") or "upload.wav")
        upload_dir = self.out_dir / "uploads"
        upload_dir.mkdir(parents=True, exist_ok=True)
        stem, ext = os.path.splitext(name)
        dest = upload_dir / ("%s_%s%s" % (time.strftime("%Y%m%d_%H%M%S"), stem, ext))
        part = dest.with_suffix(dest.suffix + ".part")
        remaining = length
        try:
            with open(part, "wb") as fh:
                while remaining > 0:
                    chunk = self.rfile.read(min(65536, remaining))
                    if not chunk:
                        break
                    fh.write(chunk)
                    remaining -= len(chunk)
            if remaining != 0 or part.stat().st_size != length:
                raise IOError("upload was truncated")
            os.replace(part, dest)
        except Exception as exc:
            try:
                if part.exists():
                    part.unlink()
            except Exception:
                pass
            self._json(HTTPStatus.BAD_REQUEST, {"ok": False, "error": {"code": "UPLOAD_FAILED", "message": str(exc)}})
            return
        self._call_transcribe(str(dest), language, use_itn, model)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="zASR-Whisper responsive WebUI demo (LingoFuse HTTP Bridge backend)")
    ap.add_argument("--host", default="0.0.0.0", help="listen address (default 0.0.0.0 so phones on the LAN can connect)")
    ap.add_argument("--port", type=int, default=8092)
    ap.add_argument("--bridge", default="http://127.0.0.1:8082", help="LingoFuse HTTP Bridge base URL")
    ap.add_argument("--out-dir", default=None, help="upload/output directory (default from config/service.json)")
    args = ap.parse_args(argv)

    out_dir = _resolve_out_dir(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    DemoHandler.bridge_url = args.bridge
    DemoHandler.out_dir = out_dir
    httpd = ThreadingHTTPServer((args.host, args.port), DemoHandler)
    print("[web] zASR-Whisper WebUI: http://127.0.0.1:%d/" % args.port, flush=True)
    print("[web] LingoFuse HTTP Bridge: %s/ASR/asr.transcribe" % args.bridge.rstrip("/"), flush=True)
    print("[web] Upload directory: %s" % (out_dir / "uploads"), flush=True)
    print("[web] Phone access: http://<this-PC-LAN-IP>:%d/" % args.port, flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())