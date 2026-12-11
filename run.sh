#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BRIDGE_APP="$ROOT_DIR/bridge/AirPodsLabBridge.app"
WEB_PORT="${AIRPODS_LAB_PORT:-8766}"

# Optional argument: ./run.sh 3d-targets jumps straight into an app
TARGET_PATH=""
if [[ "${1:-}" != "" ]]; then
  TARGET_PATH="apps/${1}/"
fi
TARGET_URL="http://127.0.0.1:${WEB_PORT}/${TARGET_PATH}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "⚠️  AirPods CoreMotion bridge requires macOS 14+."
  echo "   Starting web-only AirPods Lab on ${TARGET_URL}..."
  exec python3 -m http.server "$WEB_PORT" --directory "$ROOT_DIR"
fi

# 1. Stop any running bridge, then build native Swift macOS bridge app (~2s, zero external dependencies)
pkill -x AirPodsLabBridge 2>/dev/null || true
bash "$ROOT_DIR/bridge/build.sh"

# 2. Start lightweight local HTTP server for the hub and all apps
echo "🌐 Serving AirPods Lab on ${TARGET_URL}"
python3 -m http.server "$WEB_PORT" --bind 127.0.0.1 --directory "$ROOT_DIR" >/dev/null 2>&1 &
HTTP_PID=$!

cleanup() {
  echo ""
  echo "🛑 Stopping local web server..."
  kill "$HTTP_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# 3. Launch AirPodsLabBridge.app (menu-bar app streaming ws://127.0.0.1:8765)
echo "🎧 Launching AirPods Lab Bridge (look for '🎧 Lab' in your menu bar)..."
echo "   Tip: Accept the macOS 'Motion & Fitness' prompt when it pops up."
open --env "AIRPODS_LAB_URL=${TARGET_URL}" "$BRIDGE_APP"
sleep 1

# 4. Open browser
open "$TARGET_URL"

echo ""
echo "✨ AirPods Lab is running! Press Ctrl+C here to stop the web server (quit '🎧 Lab' from the menu bar when done)."
wait "$HTTP_PID"
