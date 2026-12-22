# -*- coding: utf-8 -*-
"""Configuration and LingoFuse import helpers for zASR-Whisper.

Machine-specific paths live in ``config/service.json``.  Override the file
with ``ASR_LF_CONFIG`` (or ``--config``) and the data root with
``ASR_LAB_ROOT``.  Repository paths are derived from this file's location so
the same tree runs from any drive or mount point.
"""

from __future__ import annotations

import json
import os
import sys
from typing import Any, Dict, Optional

SERVICE_APP_NAME = "ASR"
DEFAULT_ENDPOINT = "ipc:asr"

API_INFO = "asr.info"
API_HEALTH = "asr.health"
API_LIST_MODELS = "asr.list_models"
API_LIST_LANGUAGES = "asr.list_languages"
API_TRANSCRIBE = "asr.transcribe"
API_PING = "asr.ping"
API_BYE = "asr.bye"
API_SHUTDOWN = "asr.shutdown"


def repo_root() -> str:
    """Root of the zASR-Whisper tree (this file is <root>/src/zasr/config.py)."""
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def _read_json(path: str) -> Dict[str, Any]:
    try:
        with open(path, "r", encoding="utf-8-sig") as fh:
            data = json.load(fh)
        return data if isinstance(data, dict) else {}
    except Exception:  # noqa: BLE001 - caller reports missing or broken config
        return {}


def config_path(explicit: Optional[str] = None) -> str:
    if explicit:
        return os.path.abspath(explicit)
    env = os.environ.get("ASR_LF_CONFIG")
    if env:
        return os.path.abspath(env)
    return os.path.join(repo_root(), "config", "service.json")


def _resolve(path: Optional[str]) -> Optional[str]:
    if not path:
        return path
    if os.path.isabs(path):
        return os.path.normpath(path)
    return os.path.abspath(os.path.join(repo_root(), path))


def _expand(value: Any, data_root_path: str) -> Any:
    """Expand ``${ASR_LAB_ROOT}``, ``${REPO_ROOT}`` and environment variables."""
    if isinstance(value, str):
        value = value.replace("${ASR_LAB_ROOT}", data_root_path)
        value = value.replace("${REPO_ROOT}", repo_root())
        return os.path.expandvars(value)
    if isinstance(value, list):
        return [_expand(v, data_root_path) for v in value]
    if isinstance(value, dict):
        return {k: _expand(v, data_root_path) for k, v in value.items()}
    return value


def load_config(explicit: Optional[str] = None) -> Dict[str, Any]:
    """Load service.json, expand paths and apply portable defaults."""
    path = config_path(explicit)
    cfg = _read_json(path)
    env_root = os.environ.get("ASR_LAB_ROOT")
    if env_root:
        data_root = os.path.abspath(env_root)
    elif cfg.get("data_root"):
        data_root = os.path.abspath(str(cfg["data_root"]))
    else:
        data_root = os.path.join(repo_root(), "data")
    cfg["data_root"] = data_root
    cfg = _expand(cfg, data_root)

    cfg.setdefault("app", SERVICE_APP_NAME)
    cfg.setdefault("endpoint", DEFAULT_ENDPOINT)
    cfg.setdefault("out_dir", os.path.join(repo_root(), "out"))
    cfg.setdefault("log_dir", "logs")
    cfg.setdefault("default_model", "whisper-large-v3-turbo")
    cfg.setdefault("max_audio_bytes", 256 * 1024 * 1024)
    cfg.setdefault("worker_start_timeout_s", 240)
    cfg.setdefault("worker_call_timeout_s", 300)
    cfg["config_path"] = path

    for key in ("out_dir", "log_dir"):
        if cfg.get(key):
            cfg[key] = _resolve(cfg[key])

    models = cfg.get("models") or {}
    if not isinstance(models, dict):
        models = {}
    for name, spec in models.items():
        if not isinstance(spec, dict):
            continue
        spec.setdefault("id", name)
        for key in ("python", "model_dir"):
            if spec.get(key):
                spec[key] = _resolve(spec[key])
        # One config works on Windows and Linux: if the configured Windows
        # interpreter path does not exist, try the POSIX layout of the same venv.
        py = spec.get("python")
        if py and not os.path.isfile(py):
            env_dir = os.path.dirname(os.path.dirname(py))
            for cand in (
                os.path.join(env_dir, "bin", "python"),
                os.path.join(env_dir, "bin", "python3"),
                os.path.join(env_dir, "Scripts", "python.exe"),
            ):
                if os.path.isfile(cand):
                    spec["python"] = os.path.normpath(cand)
                    break
        aliases = spec.get("aliases") or []
        if isinstance(aliases, str):
            aliases = [aliases]
        spec["aliases"] = [str(a) for a in aliases]
    cfg["models"] = models
    return cfg


def model_aliases(cfg: Dict[str, Any]) -> Dict[str, str]:
    """Map every alias and model id (lower-case) to its canonical model id."""
    out: Dict[str, str] = {}
    for name, spec in (cfg.get("models") or {}).items():
        out[name.lower()] = name
        for alias in spec.get("aliases") or []:
            out[str(alias).strip().lower()] = name
    return out


def lingofuse_source() -> Optional[str]:
    """Directory containing the vendored ``lingofuse`` Python package."""
    env = os.environ.get("LF_SRC")
    if env and os.path.isdir(env):
        return os.path.abspath(env)
    vendored = os.path.join(repo_root(), "vendor")
    if os.path.isfile(os.path.join(vendored, "lingofuse", "__init__.py")):
        return vendored
    return None


def ensure_lingofuse_importable() -> str:
    """Put the vendored LingoFuse package ahead of site-packages."""
    src = lingofuse_source()
    if src:
        while src in sys.path:
            sys.path.remove(src)
        sys.path.insert(0, src)
    import lingofuse  # noqa: WPS433 - late import loads the native DLL

    return os.path.dirname(os.path.abspath(lingofuse.__file__))