#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BRIDGE_APP="$ROOT_DIR/bridge/AirPodsLabBridge.app"
WEB_PORT="${AIRPODS_LAB_PORT:-8766}"

# Optional argument: ./run.sh 3d-targets jumps straight into an app
TARGET_PATH=""
if [[ "${1:-}" != "" ]]; then
  if [[ ! -d "$ROOT_DIR/apps/${1}" ]]; then
    echo "Unknown app: ${1}" >&2
    echo "Available apps:" >&2
    for d in "$ROOT_DIR"/apps/*/; do
      echo "  - $(basename "$d")" >&2
    done
    exit 1
  fi
  TARGET_PATH="apps/${1}/"
fi
TARGET_URL="http://127.0.0.1:${WEB_PORT}/${TARGET_PATH}"
OPEN_URL="${TARGET_URL}?v=$(date +%s)"

start_nocache_http() {
  python3 - "$WEB_PORT" "$ROOT_DIR" <<'PY'
import functools
import http.server
import sys

port = int(sys.argv[1])
directory = sys.argv[2]

class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate, max-age=0")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        super().end_headers()
    def log_message(self, format, *args):
        pass

handler = functools.partial(NoCacheHandler, directory=directory)
http.server.ThreadingHTTPServer.allow_reuse_address = True
with http.server.ThreadingHTTPServer(("127.0.0.1", port), handler) as httpd:
    httpd.serve_forever()
PY
}

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "⚠️  AirPods CoreMotion bridge requires macOS 14+."
  echo "   Starting web-only AirPods Lab on ${TARGET_URL}..."
  start_nocache_http
  exit 0
fi

# 1. Stop any lingering bridge or stale local web server on WEB_PORT
pkill -x AirPodsLabBridge 2>/dev/null || true
if command -v lsof >/dev/null 2>&1; then
  STALE_PIDS="$(lsof -ti "tcp:${WEB_PORT}" 2>/dev/null || true)"
  if [[ -n "$STALE_PIDS" ]]; then
    kill $STALE_PIDS 2>/dev/null || true
  fi
fi

# 2. Build native Swift macOS bridge app (~2s, zero external dependencies)
bash "$ROOT_DIR/bridge/build.sh"

# 3. Start no-cache local HTTP server for the hub and all apps
echo "🌐 Serving AirPods Lab on ${TARGET_URL} (no-cache)"
start_nocache_http &
HTTP_PID=$!

cleanup() {
  echo ""
  echo "🛑 Stopping local web server..."
  kill "$HTTP_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# 4. Launch AirPodsLabBridge.app (menu-bar app streaming ws://127.0.0.1:8765)
echo "🎧 Launching AirPods Lab Bridge (look for '🎧 Lab' in your menu bar)..."
echo "   Tip: Accept the macOS 'Motion & Fitness' prompt when it pops up."
open --env "AIRPODS_LAB_URL=${TARGET_URL}" "$BRIDGE_APP"
sleep 1

# 5. Open browser with cache-buster so updated files always load fresh
open "$OPEN_URL"

echo ""
echo "✨ AirPods Lab is running! Press Ctrl+C here to stop the web server (quit '🎧 Lab' from the menu bar when done)."
wait "$HTTP_PID"
