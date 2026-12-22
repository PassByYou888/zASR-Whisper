#!/usr/bin/env bash
# Start (or stop) the zASR-Whisper WebUI demo on Linux/macOS:
#   ASR service (ipc:asr) + LingoFuse HTTP Bridge (:8082) + Web server (:8092)
# Example:
#   ASR_LAB_ROOT=/opt/asr-lab ./demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.sh
#   ./demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.sh --stop
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
PY="${ASR_SERVICE_PYTHON:-${ASR_LF_PYTHON:-python3}}"
ENDPOINT="ipc:asr"
BRIDGE_PORT="${ASR_BRIDGE_PORT:-8082}"
WEB_PORT="${ASR_WEB_PORT:-8092}"
STOP=0

while [ $# -gt 0 ]; do
  case "$1" in
    --stop) STOP=1 ;;
    --python=*) PY="${1#*=}" ;;
    --lab-root=*) ASR_LAB_ROOT="${1#*=}" ;;
    --endpoint=*) ENDPOINT="${1#*=}" ;;
    --bridge-port=*) BRIDGE_PORT="${1#*=}" ;;
    --web-port=*) WEB_PORT="${1#*=}" ;;
    -h|--help) sed -n '2,7p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

mkdir -p "$ROOT/logs"
stop_pidfile() {
  local pf="$1"
  if [ -f "$pf" ]; then
    local pid
    pid="$(cat "$pf" 2>/dev/null || true)"
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      echo "stopped pid=$pid"
    fi
    rm -f "$pf"
  fi
}

if [ "$STOP" = "1" ]; then
  stop_pidfile "$ROOT/logs/web_demo_web.pid"
  stop_pidfile "$ROOT/logs/web_demo_bridge.pid"
  stop_pidfile "$ROOT/logs/web_demo_service.pid"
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
if [ ! -f "$ROOT/deploy/liblingofuse.so" ] && [ ! -f "$ROOT/deploy/LingoFuse64.dll" ]; then
  echo "Missing LingoFuse shared library. Copy liblingofuse.so into $ROOT/deploy/ first." >&2
  exit 2
fi
export ASR_LAB_ROOT
cd "$ROOT"

if ! pgrep -f "$ROOT/asr_lf_service.py" >/dev/null 2>&1; then
  nohup "$PY" -X utf8 "$ROOT/asr_lf_service.py" --endpoint "$ENDPOINT" > "$ROOT/logs/web_demo_service_stdout.log" 2>&1 &
  echo $! > "$ROOT/logs/web_demo_service.pid"
  echo "ASR service started: pid=$(cat "$ROOT/logs/web_demo_service.pid") endpoint=$ENDPOINT"
  sleep 2
else
  echo "ASR service already running"
fi

if ! pgrep -f "vendor/lingofuse/bridge.py.*--port $BRIDGE_PORT" >/dev/null 2>&1; then
  nohup "$PY" -X utf8 "$ROOT/vendor/lingofuse/bridge.py" --endpoint "$ENDPOINT" --app ASR \
    --port "$BRIDGE_PORT" --timeout 300000 --no-precheck > "$ROOT/logs/web_demo_bridge_stdout.log" 2>&1 &
  echo $! > "$ROOT/logs/web_demo_bridge.pid"
  echo "LingoFuse HTTP Bridge started: pid=$(cat "$ROOT/logs/web_demo_bridge.pid") port=$BRIDGE_PORT"
  sleep 2
else
  echo "LingoFuse HTTP Bridge already running on port $BRIDGE_PORT"
fi

if ! pgrep -f "serve_web_demo.py.*--port $WEB_PORT" >/dev/null 2>&1; then
  nohup "$PY" -X utf8 "$HERE/serve_web_demo.py" --port "$WEB_PORT" --bridge "http://127.0.0.1:$BRIDGE_PORT" \
    > "$ROOT/logs/web_demo_http_stdout.log" 2>&1 &
  echo $! > "$ROOT/logs/web_demo_web.pid"
  echo "WebUI started: pid=$(cat "$ROOT/logs/web_demo_web.pid") port=$WEB_PORT"
  sleep 1
else
  echo "WebUI already running on port $WEB_PORT"
fi

echo ""
echo "Local : http://127.0.0.1:$WEB_PORT/"
LAN_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
if [ -n "$LAN_IP" ]; then
  echo "Phone : http://$LAN_IP:$WEB_PORT/  (same Wi-Fi/LAN)"
fi
echo ""
echo "Stop  : $HERE/start_web_demo.sh --stop"