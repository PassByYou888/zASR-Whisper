# -*- coding: utf-8 -*-
"""Command line entry point for zASR-Whisper (App "ASR", endpoint ipc:asr).

    python asr_lf_service.py                 # bind ipc:asr and serve until asr.shutdown
    python asr_lf_service.py --endpoint ipc:asr_dev
    python asr_lf_service.py --info          # print service info JSON and exit
    python asr_lf_service.py --models        # print model table JSON and exit
    python asr_lf_service.py --selftest --audio sample.wav
    python asr_lf_service.py --selftest --audio sample.wav --language en --no-itn
"""

from __future__ import annotations

import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
if SRC not in sys.path:
    sys.path.insert(0, SRC)

DEPLOY = os.path.join(HERE, "deploy")
if os.name == "nt":
    try:
        os.add_dll_directory(DEPLOY)
    except Exception:  # noqa: BLE001
        pass
    os.environ["PATH"] = DEPLOY + os.pathsep + os.environ.get("PATH", "")


class _Tee:
    def __init__(self, path):
        os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
        self._fh = open(path, "a", encoding="utf-8", buffering=1)
        self._lock = __import__("threading").Lock()

    def log(self, msg):
        import time

        line = "%s %s" % (time.strftime("%Y-%m-%d %H:%M:%S"), msg)
        with self._lock:
            try:
                print(msg, flush=True)
            except Exception:  # noqa: BLE001
                pass
            try:
                self._fh.write(line + "\n")
                self._fh.flush()
            except Exception:  # noqa: BLE001
                pass


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(
        prog="asr_lf_service",
        description="zASR-Whisper single-model speech-to-text service over LingoFuse",
    )
    ap.add_argument("--config", default=None, help="service.json path (default: config/service.json)")
    ap.add_argument("--endpoint", default=None, help="LingoFuse endpoint (default from config: ipc:asr)")
    ap.add_argument("--info", action="store_true", help="print asr.info JSON and exit")
    ap.add_argument("--models", action="store_true", help="print asr.list_models JSON and exit")
    ap.add_argument("--selftest", action="store_true", help="transcribe one local audio file in-process and exit")
    ap.add_argument("--audio", default=None, help="audio file path for --selftest")
    ap.add_argument("--model", default=None, help="model id/alias for --selftest (default: whisper-large-v3-turbo)")
    ap.add_argument("--language", default="auto", help="language hint for --selftest: auto, en, zh, yue, ja, ko, fr, de, es, ru, ar, or any Whisper language code")
    ap.add_argument("--no-itn", action="store_true", help="disable inverse text normalization for --selftest")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args(argv)

    from zasr import config
    from zasr.engine import EngineRegistry

    cfg = config.load_config(args.config)

    if args.info or args.models or args.selftest:
        reg = EngineRegistry(cfg)
        try:
            if args.info:
                print(json.dumps(reg.info(), ensure_ascii=False, indent=2))
                return 0
            if args.models:
                print(json.dumps(reg.list_models(), ensure_ascii=False, indent=2))
                return 0
            if not args.audio:
                print(json.dumps({"ok": False, "error": "--selftest requires --audio <file>"}, ensure_ascii=False))
                return 2
            params = {
                "model": args.model or cfg.get("default_model"),
                "audio_path": args.audio,
                "language": args.language,
                "use_itn": not args.no_itn,
            }
            res = reg.transcribe(params)
            print(json.dumps({"ok": True, "data": res}, ensure_ascii=False, indent=2))
            return 0
        except Exception as exc:  # noqa: BLE001
            print(json.dumps({"ok": False, "error": "%s: %s" % (type(exc).__name__, exc)}, ensure_ascii=False))
            return 1
        finally:
            reg.shutdown_all()

    from zasr.lfbridge import ASRService

    log_path = os.path.join(cfg.get("log_dir") or os.path.join(HERE, "logs"), "asr_service.log")
    tee = _Tee(log_path)
    registry = EngineRegistry(cfg)
    svc = ASRService(cfg, endpoint=args.endpoint, logger=tee.log, verbose=args.verbose, engine=registry)
    try:
        svc.start()
    except Exception as exc:  # noqa: BLE001
        tee.log("[asr.service] failed to start: %s: %s" % (type(exc).__name__, exc))
        return 2
    try:
        while True:
            import time

            time.sleep(0.5)
    except KeyboardInterrupt:
        svc.stop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())