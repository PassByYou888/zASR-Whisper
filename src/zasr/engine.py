# -*- coding: utf-8 -*-
"""Model registry and worker-process manager for zASR-Whisper.

Each ASR model runs in its own persistent worker process, so its Python
environment and dependency pins stay isolated from the small stdlib-only
LingoFuse control service.  The worker protocol is newline-delimited JSON over
stdin/stdout.
"""

from __future__ import annotations

import json
import os
import queue
import subprocess
import sys
import threading
import time
from typing import Any, Dict, List, Optional

from . import config, proto

_EOF = object()
_ALLOWED_EXTENSIONS = {".wav", ".mp3", ".flac", ".m4a", ".ogg", ".opus", ".aac", ".wma", ".webm"}
_SUPPORTED_LANGUAGES = ["auto", "zh", "en", "yue", "ja", "ko"]


class WorkerProcess:
    """One persistent ASR model worker subprocess."""

    def __init__(self, name: str, spec: Dict[str, Any], cfg: Dict[str, Any]) -> None:
        self.name = name
        self.spec = spec
        self.cfg = cfg
        self.proc: Optional[subprocess.Popen] = None
        self.info: Dict[str, Any] = {}
        self.last_error: str = ""
        self.stack: List[str] = []
        self._stdout_q: "queue.Queue[Any]" = queue.Queue()
        self._stderr_tail: List[str] = []
        self._stderr_lock = threading.Lock()
        self._lock = threading.Lock()
        self._seq = 0
        self._log_path = ""

    def alive(self) -> bool:
        return self.proc is not None and self.proc.poll() is None

    def log_dir(self) -> str:
        d = self.cfg.get("log_dir") or os.path.join(config.repo_root(), "logs")
        os.makedirs(d, exist_ok=True)
        return d

    def stderr_tail(self, n: int = 30) -> str:
        with self._stderr_lock:
            return "".join(self._stderr_tail[-n:])

    def _reader_stdout(self) -> None:
        proc = self.proc
        assert proc is not None and proc.stdout is not None
        for raw in proc.stdout:
            try:
                obj = json.loads(raw)
            except Exception:  # noqa: BLE001 - stray library output
                with self._stderr_lock:
                    self._stderr_tail.append("[stdout-nonjson] " + raw[:500])
                    del self._stderr_tail[:-200]
                continue
            self._stdout_q.put(obj)
        self._stdout_q.put(_EOF)

    def _reader_stderr(self) -> None:
        proc = self.proc
        assert proc is not None and proc.stderr is not None
        try:
            with open(self._log_path, "a", encoding="utf-8", errors="replace") as fh:
                for raw in proc.stderr:
                    fh.write(raw)
                    fh.flush()
                    with self._stderr_lock:
                        self._stderr_tail.append(raw)
                        del self._stderr_tail[:-200]
        except Exception:  # noqa: BLE001 - logging must never kill reader
            pass

    def ensure_started(self) -> None:
        with self._lock:
            if self.alive() and self.info:
                return
            if self.alive() and not self.info:
                self._kill_locked()
            self._start_locked()

    def _start_locked(self) -> None:
        spec = self.spec
        python = spec.get("python")
        if not python or not os.path.isfile(python):
            raise proto.ProtocolError(
                proto.E_MODEL_NOT_READY,
                "model %s Python interpreter not found: %s" % (self.name, python),
            )
        model_dir = spec.get("model_dir")
        if spec.get("require_model", True) and model_dir and not os.path.isdir(model_dir):
            raise proto.ProtocolError(
                proto.E_MODEL_MISSING,
                "model %s directory missing: %s" % (self.name, model_dir),
            )
        required = spec.get("required_files") or []
        if model_dir:
            for rel in required:
                fp = os.path.join(model_dir, str(rel).replace("/", os.sep))
                if not os.path.isfile(fp) or os.path.getsize(fp) <= 0:
                    raise proto.ProtocolError(
                        proto.E_MODEL_INCOMPLETE,
                        "model %s is missing required file: %s" % (self.name, rel),
                    )

        root = config.repo_root()
        src = os.path.join(root, "src")
        env = os.environ.copy()
        old = env.get("PYTHONPATH", "")
        env["PYTHONPATH"] = src + (os.pathsep + old if old else "")
        env["PYTHONUTF8"] = "1"
        env["PYTHONIOENCODING"] = "utf-8"
        if os.environ.get("ASR_DEVICE"):
            env["ASR_DEVICE"] = os.environ["ASR_DEVICE"]

        self._log_path = os.path.join(self.log_dir(), "worker_%s.log" % self.name)
        started = time.time()
        creationflags = 0
        if os.name == "nt":
            creationflags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        cmd = [
            python,
            "-u",
            "-X",
            "utf8",
            "-m",
            "zasr.workers.worker_main",
            "--model",
            self.name,
            "--config",
            self.cfg["config_path"],
        ]
        try:
            self.proc = subprocess.Popen(
                cmd,
                cwd=root,
                env=env,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                errors="replace",
                bufsize=1,
                creationflags=creationflags,
            )
        except Exception as exc:  # noqa: BLE001
            raise proto.ProtocolError(proto.E_MODEL_NOT_READY, "worker spawn failed: %s" % exc)

        self._stdout_q = queue.Queue()
        self._stderr_tail = []
        self.info = {}
        self.last_error = ""
        threading.Thread(target=self._reader_stdout, name="asr-out-" + self.name, daemon=True).start()
        threading.Thread(target=self._reader_stderr, name="asr-err-" + self.name, daemon=True).start()

        timeout = float(spec.get("start_timeout_s") or self.cfg.get("worker_start_timeout_s") or 240)
        deadline = time.time() + timeout
        while True:
            remain = deadline - time.time()
            if remain <= 0:
                tail = self.stderr_tail()
                self._kill_locked()
                raise proto.ProtocolError(
                    proto.E_MODEL_NOT_READY,
                    "model %s worker start timed out after %.0fs" % (self.name, timeout),
                    detail=tail,
                )
            try:
                ev = self._stdout_q.get(timeout=min(1.0, remain))
            except queue.Empty:
                if self.proc.poll() is not None:
                    ev = _EOF
                else:
                    continue
            if ev is _EOF:
                tail = self.stderr_tail()
                code = self.proc.poll()
                self._kill_locked()
                raise proto.ProtocolError(
                    proto.E_MODEL_LOAD_FAILED if code not in (0, None) else proto.E_MODEL_NOT_READY,
                    "model %s worker exited during start (code=%s)" % (self.name, code),
                    detail=tail,
                )
            kind = ev.get("event")
            if kind == "ready":
                self.info = ev.get("info") or {}
                self.stack.append("started pid=%s in %.1fs" % (self.proc.pid, time.time() - started))
                del self.stack[:-50]
                return
            if kind == "failed":
                self.last_error = ev.get("error") or "init failed"
                tail = (ev.get("trace") or "") + "\n" + self.stderr_tail()
                self._kill_locked()
                raise proto.ProtocolError(
                    proto.E_MODEL_LOAD_FAILED,
                    "model %s failed to initialise: %s" % (self.name, self.last_error),
                    detail=tail,
                )

    def call(self, cmd: str, timeout: float, **params: Any) -> Dict[str, Any]:
        self.ensure_started()
        with self._lock:
            if not self.alive() or self.proc is None or self.proc.stdin is None:
                self.info = {}
                raise proto.ProtocolError(proto.E_MODEL_NOT_READY, "model %s worker is not running" % self.name)
            self._seq += 1
            mid = self._seq
            msg = {"id": mid, "cmd": cmd}
            msg.update(params)
            try:
                self.proc.stdin.write(json.dumps(msg, ensure_ascii=False) + "\n")
                self.proc.stdin.flush()
            except Exception as exc:  # noqa: BLE001
                self._kill_locked()
                raise proto.ProtocolError(proto.E_MODEL_NOT_READY, "model %s write failed: %s" % (self.name, exc))
            deadline = time.time() + timeout
            while True:
                remain = deadline - time.time()
                if remain <= 0:
                    self._kill_locked()
                    raise proto.ProtocolError(
                        proto.E_INFERENCE_FAILED,
                        "model %s timed out after %.0fs" % (self.name, timeout),
                        detail=self.stderr_tail(),
                    )
                try:
                    ev = self._stdout_q.get(timeout=min(0.5, remain))
                except queue.Empty:
                    if self.proc.poll() is not None:
                        ev = _EOF
                    else:
                        continue
                if ev is _EOF:
                    code = self.proc.poll()
                    tail = self.stderr_tail()
                    self._kill_locked()
                    raise proto.ProtocolError(
                        proto.E_INFERENCE_FAILED,
                        "model %s worker exited (code=%s)" % (self.name, code),
                        detail=tail,
                    )
                if ev.get("id") != mid:
                    continue
                if ev.get("ok"):
                    return ev.get("data") or {}
                err = ev.get("error") or "model failed"
                tail = (ev.get("trace") or "") + "\n" + self.stderr_tail(10)
                if "out of memory" in str(err).lower():
                    self._kill_locked()
                raise proto.ProtocolError(proto.E_INFERENCE_FAILED, "model %s: %s" % (self.name, err), detail=tail)

    def _kill_locked(self) -> None:
        proc = self.proc
        self.proc = None
        self.info = {}
        if proc is not None:
            try:
                if proc.poll() is None:
                    proc.kill()
                proc.wait(timeout=5)
            except Exception:  # noqa: BLE001
                pass
        self._stdout_q = queue.Queue()

    def stop(self) -> None:
        with self._lock:
            proc = self.proc
            if proc is not None and proc.poll() is None:
                try:
                    if proc.stdin is not None:
                        self._seq += 1
                        proc.stdin.write(json.dumps({"id": self._seq, "cmd": "shutdown"}) + "\n")
                        proc.stdin.flush()
                    proc.wait(timeout=3)
                except Exception:  # noqa: BLE001
                    pass
            self._kill_locked()


class EngineRegistry:
    """Owns model workers and implements the asr.* API handlers."""

    def __init__(self, cfg: Dict[str, Any]) -> None:
        self.cfg = cfg
        self.started_at = time.time()
        self.transcribe_count = 0
        self.fail_count = 0
        self._aliases = config.model_aliases(cfg)
        self._workers: Dict[str, WorkerProcess] = {
            name: WorkerProcess(name, spec, cfg)
            for name, spec in (cfg.get("models") or {}).items()
            if isinstance(spec, dict)
        }
        self._counter_lock = threading.Lock()

    def _resolve_model(self, raw: Any) -> str:
        if raw is None or str(raw).strip() == "" or str(raw).strip().lower() == "auto":
            name = str(self.cfg.get("default_model") or "whisper-large-v3-turbo")
        else:
            name = self._aliases.get(str(raw).strip().lower(), "")
        if not name or name not in self._workers:
            raise proto.ProtocolError(
                proto.E_UNKNOWN_MODEL,
                "unknown model %r (known: %s)" % (raw, ", ".join(sorted(self._workers))),
            )
        return name

    def _model_complete(self, spec: Dict[str, Any]) -> bool:
        model_dir = spec.get("model_dir")
        if not model_dir:
            return True
        if not os.path.isdir(model_dir):
            return False
        for rel in spec.get("required_files") or []:
            fp = os.path.join(model_dir, str(rel).replace("/", os.sep))
            if not os.path.isfile(fp) or os.path.getsize(fp) <= 0:
                return False
        for _base, _dirs, files in os.walk(model_dir):
            for fn in files:
                if fn.lower().endswith((".incomplete", ".part")):
                    return False
        return True

    def _model_status(self, name: str) -> Dict[str, Any]:
        spec = self.cfg["models"][name]
        worker = self._workers[name]
        enabled = bool(spec.get("enabled", True))
        python = spec.get("python") or ""
        python_ok = bool(python) and os.path.isfile(python)
        model_ok = self._model_complete(spec)
        running = worker.alive() and bool(worker.info)
        if not enabled:
            status = "disabled"
        elif not python_ok:
            status = "python_missing"
        elif not model_ok:
            status = "model_incomplete"
        elif running:
            status = "ready"
        else:
            status = "stopped"
        device = (worker.info.get("device") if running else None) or spec.get("device") or ""
        if device == "auto":
            device = "auto (cpu/cuda at first load)"
        return {
            "id": name,
            "title": spec.get("title") or name,
            "upstream": spec.get("upstream") or "",
            "runtime": spec.get("runtime") or "faster-whisper / CTranslate2",
            "license": spec.get("license") or "",
            "languages": spec.get("languages") or list(_SUPPORTED_LANGUAGES),
            "device": device,
            "enabled": enabled,
            "python_ok": python_ok,
            "model_ok": model_ok,
            "running": running,
            "status": status,
            "notes": spec.get("notes") or "",
        }

    def info(self) -> Dict[str, Any]:
        models = {name: self._model_status(name) for name in self._workers}
        ready = [n for n, s in models.items() if s["status"] == "ready"]
        return {
            "service": "zASR-Whisper",
            "version": __import__("zasr").__version__,
            "protocol": proto.PROTOCOL_VERSION,
            "app": self.cfg.get("app"),
            "default_model": self.cfg.get("default_model"),
            "models_total": len(models),
            "models_ready": ready,
            "uptime_s": round(time.time() - self.started_at, 1),
            "transcribe_count": self.transcribe_count,
            "fail_count": self.fail_count,
            "out_dir": self.cfg.get("out_dir"),
            "python": sys.version.split()[0],
        }

    def health(self) -> Dict[str, Any]:
        data = self.info()
        data["models"] = {name: self._model_status(name) for name in self._workers}
        return data

    def list_models(self) -> Dict[str, Any]:
        rows = [self._model_status(name) for name in self._workers]
        rows.sort(key=lambda r: (not r["enabled"], r["id"]))
        return {"models": rows, "default": self.cfg.get("default_model")}

    def list_languages(self, params: Dict[str, Any]) -> Dict[str, Any]:
        name = self._resolve_model(params.get("model"))
        spec = self.cfg["models"][name]
        langs = spec.get("languages") or list(_SUPPORTED_LANGUAGES)
        return {"model": name, "languages": langs, "default": "auto"}

    def transcribe(self, params: Dict[str, Any]) -> Dict[str, Any]:
        name = self._resolve_model(params.get("model") or params.get("engine"))
        spec = self.cfg["models"][name]
        if not spec.get("enabled", True):
            raise proto.ProtocolError(proto.E_MODEL_DISABLED, "model %s is disabled in service.json" % name)

        raw_path = params.get("audio_path") or params.get("input") or ""
        if not isinstance(raw_path, str) or not raw_path.strip():
            raise proto.ProtocolError(proto.E_AUDIO_REQUIRED, "params.audio_path must be a local audio file path")
        audio_path = os.path.abspath(raw_path.strip())
        if not os.path.isfile(audio_path):
            raise proto.ProtocolError(proto.E_AUDIO_NOT_FOUND, "audio file does not exist: %s" % audio_path)
        size = os.path.getsize(audio_path)
        if size <= 0:
            raise proto.ProtocolError(proto.E_AUDIO_EMPTY, "audio file is empty: %s" % audio_path)
        max_bytes = int(self.cfg.get("max_audio_bytes") or 256 * 1024 * 1024)
        if size > max_bytes:
            raise proto.ProtocolError(
                proto.E_AUDIO_TOO_LARGE,
                "audio file is %.1f MB; limit is %.1f MB" % (size / 1048576.0, max_bytes / 1048576.0),
            )
        ext = os.path.splitext(audio_path)[1].lower()
        if ext not in _ALLOWED_EXTENSIONS:
            raise proto.ProtocolError(
                proto.E_AUDIO_UNSUPPORTED,
                "unsupported audio extension %r (allowed: %s)" % (ext or "(none)", ", ".join(sorted(_ALLOWED_EXTENSIONS))),
            )

        language = str(params.get("language") or "auto").strip().lower()
        if language in ("", "detect", "auto-detect"):
            language = "auto"
        allowed_languages = spec.get("languages") or list(_SUPPORTED_LANGUAGES)
        if language not in allowed_languages:
            raise proto.ProtocolError(
                proto.E_LANGUAGE_UNSUPPORTED,
                "language %r is not supported for %s (choose: %s)"
                % (language, name, ", ".join(allowed_languages)),
            )
        use_itn = params.get("use_itn", True)
        if isinstance(use_itn, str):
            use_itn = use_itn.strip().lower() not in ("0", "false", "no", "off", "")
        else:
            use_itn = bool(use_itn)
        context = str(params.get("context") or params.get("prompt") or "").strip()[:2000]
        raw_hotwords = params.get("hotwords") or ""
        if isinstance(raw_hotwords, (list, tuple)):
            hotwords = "、".join(str(x).strip() for x in raw_hotwords if str(x).strip())
        else:
            hotwords = str(raw_hotwords).strip()[:500]

        worker = self._workers[name]
        timeout = float(spec.get("call_timeout_s") or self.cfg.get("worker_call_timeout_s") or 300)
        with self._counter_lock:
            self.transcribe_count += 1
        t0 = time.time()
        try:
            res = worker.call(
                "transcribe",
                timeout,
                audio_path=audio_path,
                language=language,
                use_itn=use_itn,
                context=context,
                hotwords=hotwords,
            )
        except Exception:
            with self._counter_lock:
                self.fail_count += 1
            raise
        wall_ms = round((time.time() - t0) * 1000.0, 1)
        res = dict(res or {})
        res["model"] = name
        res["model_id"] = res.get("model_id") or name
        res["audio_path"] = audio_path
        res["audio_bytes"] = size
        res["audio_format"] = ext.lstrip(".")
        res["requested_language"] = language
        res["requested_itn"] = use_itn
        res["requested_context"] = bool(context or hotwords)
        res["requested_context_chars"] = len(context)
        res["requested_hotwords"] = bool(hotwords)
        res["wall_ms"] = wall_ms
        return res

    def ping(self) -> Dict[str, Any]:
        return {"pong": True, "uptime_s": round(time.time() - self.started_at, 1)}

    def shutdown_all(self) -> None:
        for worker in self._workers.values():
            try:
                worker.stop()
            except Exception:  # noqa: BLE001
                pass