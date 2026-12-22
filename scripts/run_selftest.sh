#!/usr/bin/env bash
# Run one in-process transcription self-test on Linux/macOS (no LingoFuse mesh needed).
# Example:
#   ASR_LAB_ROOT=/opt/asr-lab ./scripts/run_selftest.sh --audio samples/en.mp3 --language auto
#   ASR_LAB_ROOT=/opt/asr-lab ./scripts/run_selftest.sh --audio samples/en.mp3 --device cuda
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PY="${ASR_SERVICE_PYTHON:-python3}"
AUDIO=""
LANGUAGE="auto"
DEVICE="auto"
NO_ITN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --python=*) PY="${1#*=}" ;;
    --lab-root=*) ASR_LAB_ROOT="${1#*=}" ;;
    --audio=*) AUDIO="${1#*=}" ;;
    --language=*) LANGUAGE="${1#*=}" ;;
    --device=*) DEVICE="${1#*=}" ;;
    --no-itn) NO_ITN=1 ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

if [ -z "${ASR_LAB_ROOT:-}" ]; then
  echo "ASR_LAB_ROOT is not set. Export it or pass --lab-root=/path/to/asr-lab." >&2
  exit 2
fi
if [ -z "$AUDIO" ]; then
  echo "Missing --audio=/path/to/audio.wav" >&2
  exit 2
fi
if [ "$DEVICE" = "cpu" ] || [ "$DEVICE" = "cuda" ]; then
  export ASR_DEVICE="$DEVICE"
else
  unset ASR_DEVICE || true
fi
export ASR_LAB_ROOT
ARGS=(-X utf8 "$ROOT/asr_lf_service.py" --selftest --audio "$AUDIO" --language "$LANGUAGE")
if [ "$NO_ITN" = "1" ]; then ARGS+=(--no-itn); fi
exec "$PY" "${ARGS[@]}"