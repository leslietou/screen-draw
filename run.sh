#!/usr/bin/env bash
# Builds a release Screen Draw.app into ./build and opens it.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/ScreenDraw.app"
ICON_CACHE="build/.icon/AppIcon.icns"

echo "Building release…"
swift build -c release --product ScreenDraw 2>&1 | grep -Ev "^warning: 'screen-draw'" || true
BIN="$(swift build -c release --product ScreenDraw --show-bin-path)/ScreenDraw"
[ -x "$BIN" ] || { echo "Build failed."; exit 1; }

if [ ! -f "$ICON_CACHE" ] || [ Support/make-icon.swift -nt "$ICON_CACHE" ]; then
  echo "Drawing the icon…"
  mkdir -p build/.icon
  rm -rf build/.icon/AppIcon.iconset
  swift Support/make-icon.swift build/.icon/AppIcon.iconset
  iconutil -c icns build/.icon/AppIcon.iconset -o "$ICON_CACHE"
fi

echo "Assembling ${APP}…"
osascript -e 'tell application id "com.screendraw.app" to quit' >/dev/null 2>&1 || true
pkill -x ScreenDraw >/dev/null 2>&1 || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ScreenDraw"
strip -x "$APP/Contents/MacOS/ScreenDraw" 2>/dev/null || true
cp Support/Info.plist "$APP/Contents/Info.plist"
cp "$ICON_CACHE" "$APP/Contents/Resources/AppIcon.icns"

echo "Signing (ad hoc)…"
codesign --force --sign - "$APP" >/dev/null

echo "Opening…"
open "$APP"
echo "Done. Size: $(du -sh "$APP" | cut -f1)"
