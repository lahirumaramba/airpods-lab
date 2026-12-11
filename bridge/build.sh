#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$SCRIPT_DIR/AirPodsLabBridge.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"

echo "🔨 Building AirPodsLabBridge.app..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

swiftc -O -swift-version 5 \
  -framework AppKit \
  -framework CoreMotion \
  -framework CryptoKit \
  -framework Foundation \
  "$SCRIPT_DIR/AirPodsBridge.swift" \
  -o "$MACOS_DIR/AirPodsLabBridge"

cp "$SCRIPT_DIR/Info.plist" "$CONTENTS_DIR/Info.plist"

# Ad-hoc sign so macOS TCC reliably persists Motion & Fitness permission
codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true

echo "✅ Built $APP_DIR"
