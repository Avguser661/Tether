#!/usr/bin/env bash
# Builds DroidMirror.app (release, ad-hoc signed — no Apple Developer account needed).
# Usage: scripts/build_app.sh [--install]   (--install copies it to /Applications)
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="DroidMirror"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

echo "▸ Compiling (release, universal)…"
if swift build -c release --arch arm64 --arch x86_64 >/dev/null 2>&1; then
  BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/$APP_NAME"
else
  echo "  (universal build unavailable; building for this Mac's architecture)"
  swift build -c release
  BIN="$(swift build -c release --show-bin-path)/$APP_NAME"
fi

echo "▸ Assembling $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp Support/Info.plist "$APP/Contents/Info.plist"
[ -f Support/AppIcon.icns ] && cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "▸ Signing (ad-hoc)…"
codesign --force --deep --sign - --entitlements Support/DroidMirror.entitlements "$APP"
codesign --verify --verbose=1 "$APP"

if [[ "${1:-}" == "--install" ]]; then
  echo "▸ Installing to /Applications…"
  osascript -e 'quit app "DroidMirror"' 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  echo "✓ Installed /Applications/$APP_NAME.app"
else
  echo "✓ Built $APP  (run with --install to copy into /Applications)"
fi
