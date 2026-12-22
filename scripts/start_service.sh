#!/usr/bin/env bash
# Start (or stop) the zASR-Whisper resident LingoFuse service on Linux/macOS.
# Requires ASR_LAB_ROOT to contain envs/whisper and models/faster-whisper-large-v3-turbo.
# Example:
#   ASR_LAB_ROOT=/opt/asr-lab ./scripts/start_service.sh
#   ./scripts/start_service.sh --stop
#   ASR_LAB_ROOT=/opt/asr-lab ./scripts/start_service.sh --foreground
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PY="${ASR_SERVICE_PYTHON:-python3}"
ENDPOINT="ipc:asr"
CONFIG=""
STOP=0
FOREGROUND=0

while [ $# -gt 0 ]; do
  case "$1" in
    --stop) STOP=1 ;;
    --foreground) FOREGROUND=1 ;;
    --python=*) PY="${1#*=}" ;;
    --lab-root=*) ASR_LAB_ROOT="${1#*=}" ;;
    --endpoint=*) ENDPOINT="${1#*=}" ;;
    --config=*) CONFIG="${1#*=}" ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

mkdir -p "$ROOT/logs"
if [ "$STOP" = "1" ]; then
  pkill -f "$ROOT/asr_lf_service.py" 2>/dev/null || true
  echo "stopped zASR-Whisper service (if it was running)"
  exit 0
fi

if [ -z "${ASR_LAB_ROOT:-}" ]; then
  echo "ASR_LAB_ROOT is not set. Export it or pass --lab-root=/path/to/asr-lab." >&2
  exit 2
fi
if ! command -v "$PY" >/dev/null 2>&1 && [ ! -x "$PY" ]; then
  echo "Python not found: $PY (set ASR_SERVICE_PYTHON or --python=...)" >&2
  exit 2
fi

needs_lib=1
if [ -f "$ROOT/deploy/liblingofuse.so" ] || [ -f "$ROOT/deploy/LingoFuse64.dll" ]; then
  needs_lib=0
elif command -v ldconfig >/dev/null 2>&1 && ldconfig -p 2>/dev/null | grep -q 'liblingofuse\.so'; then
  needs_lib=0
fi
if [ "$needs_lib" = "1" ]; then
  echo "Missing LingoFuse shared library. Copy liblingofuse.so (and its dependencies) into $ROOT/deploy/ first." >&2
  exit 2
fi

export ASR_LAB_ROOT
ARGS=(-X utf8 "$ROOT/asr_lf_service.py" --endpoint "$ENDPOINT")
if [ -n "$CONFIG" ]; then ARGS+=(--config "$CONFIG"); fi

if [ "$FOREGROUND" = "1" ]; then
  cd "$ROOT"
  exec "$PY" "${ARGS[@]}"
fi

if pgrep -f "$ROOT/asr_lf_service.py" >/dev/null 2>&1; then
  echo "service already running (pid $(pgrep -f "$ROOT/asr_lf_service.py" | head -n 1))"
  exit 0
fi
cd "$ROOT"
nohup "$PY" "${ARGS[@]}" > "$ROOT/logs/service_stdout.log" 2>&1 &
echo $! > "$ROOT/logs/service.pid"
echo "zASR-Whisper service started: pid=$(cat "$ROOT/logs/service.pid") endpoint=$ENDPOINT lab=$ASR_LAB_ROOT"
echo "Stop with: $ROOT/scripts/start_service.sh --stop"