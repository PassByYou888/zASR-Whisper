# -*- coding: utf-8 -*-
"""zASR-Whisper batch file transcription demo.

Scans a folder (or single audio file), calls the LingoFuse HTTP Bridge
(``POST /ASR/asr.transcribe``) for each clip, prints progress, and writes a
JSON report plus an English Markdown report.

Usage:
    python transcribe_files.py --input ../../../samples
    python transcribe_files.py --input samples --recursive --language auto --out-dir out/batch_report
"""

from __future__ import annotations

import argparse
import datetime as _dt
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[2]
DEFAULT_EXTENSIONS = {".wav", ".mp3", ".flac", ".m4a", ".ogg", ".opus", ".aac", ".wma", ".webm"}


def bridge_call(bridge: str, api: str, payload: dict, timeout: float) -> tuple[int, dict]:
    url = bridge.rstrip("/") + "/ASR/" + api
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


def collect_inputs(input_path: Path, recursive: bool, extensions: set[str]) -> list[Path]:
    if input_path.is_file():
        return [input_path]
    if not input_path.is_dir():
        raise FileNotFoundError("input path does not exist: %s" % input_path)
    it = input_path.rglob("*") if recursive else input_path.glob("*")
    rows = [p for p in it if p.is_file() and p.suffix.lower() in extensions]
    rows.sort(key=lambda p: str(p).lower())
    return rows


def shorten(text: str, limit: int = 72) -> str:
    text = " ".join(str(text or "").split())
    if len(text) <= limit:
        return text
    return text[: limit - 3] + "..."


def fmt_sec(value) -> str:
    try:
        return "%.2fs" % float(value)
    except Exception:
        return "0.00s"


def write_reports(out_dir: Path, report: dict) -> tuple[Path, Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    json_path = out_dir / "batch_report.json"
    json_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    lines = []
    lines.append("# zASR-Whisper Batch Transcription Report")
    lines.append("")
    lines.append("- Generated: %s" % report["generated_at"])
    lines.append("- Model: %s" % report["model"])
    lines.append("- Language: %s" % report["language"])
    lines.append("- ITN: %s" % ("on" if report["use_itn"] else "off"))
    lines.append("- Input: %s" % report["input"])
    lines.append("- Files: %d total, %d succeeded, %d failed" % (report["total"], report["ok_count"], report["fail_count"]))
    lines.append("- Audio processed: %s" % fmt_sec(report["total_audio_s"]))
    lines.append("- Inference time: %s" % fmt_sec(report["total_elapsed_s"]))
    lines.append("- Wall time: %s" % fmt_sec(report["wall_s"]))
    lines.append("")
    lines.append("## Results")
    lines.append("")
    for i, row in enumerate(report["items"], start=1):
        lines.append("### %d. %s" % (i, row["file"]))
        lines.append("")
        if row["ok"]:
            lines.append("- Status: ok")
            lines.append("- Language: %s" % (row.get("language") or "-"))
            lines.append("- Language confidence: %s" % row.get("language_probability", "-"))
            lines.append("- Compute type: %s" % (row.get("compute_type") or "-"))
            lines.append("- Device: %s" % (row.get("device") or "-"))
            lines.append("- Audio length: %s" % fmt_sec(row.get("duration_s")))
            lines.append("- Inference: %s (RTF %s)" % (fmt_sec(row.get("elapsed_s")), row.get("rtf")))
            lines.append("- Transcript: %s" % row.get("text", ""))
        else:
            lines.append("- Status: FAILED")
            lines.append("- Error: %s: %s" % (row.get("error_code", ""), row.get("error_message", "")))
        lines.append("")
    md_path = out_dir / "batch_report.md"
    md_path.write_text("\n".join(lines), encoding="utf-8")
    return json_path, md_path


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="zASR-Whisper batch file transcription through the LingoFuse HTTP Bridge")
    ap.add_argument("--input", required=True, help="audio file or folder to transcribe")
    ap.add_argument("--recursive", action="store_true", help="scan sub-folders too")
    ap.add_argument("--extensions", default=",".join(sorted(DEFAULT_EXTENSIONS)), help="comma-separated audio extensions")
    ap.add_argument("--language", default="auto", help="auto, en, zh, yue, ja, ko, fr, de, es, ru, ar, or any Whisper language code")
    ap.add_argument("--no-itn", action="store_true", help="disable inverse text normalization")
    ap.add_argument("--model", default="whisper-large-v3-turbo")
    ap.add_argument("--bridge", default="http://127.0.0.1:8082", help="LingoFuse HTTP Bridge base URL")
    ap.add_argument("--out-dir", default=None, help="report directory (default: <repo>/out/batch_<timestamp>)")
    ap.add_argument("--timeout", type=float, default=330.0, help="per-file bridge timeout in seconds")
    args = ap.parse_args(argv)

    exts = {"." + e.strip().lower().lstrip(".") for e in args.extensions.split(",") if e.strip()}
    input_path = Path(args.input).expanduser().resolve()
    try:
        files = collect_inputs(input_path, args.recursive, exts)
    except Exception as exc:
        print("[batch] ERROR: %s" % exc, file=sys.stderr)
        return 2
    if not files:
        print("[batch] ERROR: no audio files found in %s" % input_path, file=sys.stderr)
        return 2

    stamp = _dt.datetime.now().strftime("%Y%m%d_%H%M%S")
    out_dir = Path(args.out_dir).expanduser().resolve() if args.out_dir else (REPO_ROOT / "out" / ("batch_" + stamp))
    out_dir.mkdir(parents=True, exist_ok=True)

    print("zASR-Whisper Batch File Transcription")
    print("Input : %s" % input_path)
    print("Model : %s | Language: %s | ITN: %s" % (args.model, args.language, "off" if args.no_itn else "on"))
    print("Bridge: %s/ASR/asr.transcribe" % args.bridge.rstrip("/"))
    print("Files : %d" % len(files))
    print("-" * 78)

    wall0 = time.time()
    items = []
    total_audio = 0.0
    total_elapsed = 0.0
    ok_count = 0
    fail_count = 0
    for i, path in enumerate(files, start=1):
        t0 = time.time()
        code, obj = bridge_call(
            args.bridge,
            "asr.transcribe",
            {
                "audio_path": str(path),
                "language": args.language,
                "use_itn": not args.no_itn,
                "model": args.model,
            },
            args.timeout,
        )
        wall_ms = round((time.time() - t0) * 1000.0, 1)
        if code == 200 and obj.get("ok"):
            data = obj.get("data") or {}
            row = {
                "index": i,
                "file": path.name,
                "path": str(path),
                "ok": True,
                "text": data.get("text", ""),
                "raw_text": data.get("raw_text", ""),
                "language": data.get("language", ""),
                "language_probability": data.get("language_probability", 0),
                "compute_type": data.get("compute_type", ""),
                "device": data.get("device", ""),
                "model": data.get("model", args.model),
                "duration_s": data.get("duration_s", 0),
                "elapsed_s": data.get("elapsed_s", 0),
                "rtf": data.get("rtf", 0),
                "wall_ms": wall_ms,
                "audio_bytes": data.get("audio_bytes", path.stat().st_size),
            }
            ok_count += 1
            total_audio += float(row["duration_s"] or 0)
            total_elapsed += float(row["elapsed_s"] or 0)
            print("[%d/%d] OK   %-18s %7s audio  %7s infer  RTF %.3f  [%s/%s/%s]" % (
                i, len(files), path.name, fmt_sec(row["duration_s"]), fmt_sec(row["elapsed_s"]),
                float(row["rtf"] or 0), row["language"] or "?", row["device"] or "?", row["compute_type"] or "?"))
            print("       %s" % shorten(row["text"], 100))
        else:
            err = obj.get("error") or {}
            row = {
                "index": i,
                "file": path.name,
                "path": str(path),
                "ok": False,
                "text": "",
                "error_code": err.get("code") or ("HTTP_%s" % code),
                "error_message": err.get("message") or str(obj)[:300],
                "wall_ms": wall_ms,
            }
            fail_count += 1
            print("[%d/%d] FAIL %-18s %s: %s" % (i, len(files), path.name, row["error_code"], row["error_message"]))
        items.append(row)

    wall_s = round(time.time() - wall0, 3)
    report = {
        "demo": "_1702_ZASR_Whisper_FileReader",
        "generated_at": _dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "input": str(input_path),
        "model": args.model,
        "language": args.language,
        "use_itn": not args.no_itn,
        "bridge": args.bridge.rstrip("/") + "/ASR/asr.transcribe",
        "total": len(files),
        "ok_count": ok_count,
        "fail_count": fail_count,
        "total_audio_s": round(total_audio, 3),
        "total_elapsed_s": round(total_elapsed, 3),
        "wall_s": wall_s,
        "items": items,
    }
    json_path, md_path = write_reports(out_dir, report)
    print("-" * 78)
    print("Summary: %d/%d succeeded | audio %s | inference %s | wall %s" % (
        ok_count, len(files), fmt_sec(total_audio), fmt_sec(total_elapsed), fmt_sec(wall_s)))
    print("JSON report: %s" % json_path)
    print("MD report  : %s" % md_path)
    return 0 if fail_count == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())