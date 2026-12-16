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

if [ ! -f "$ICON_CACHE" ] || [ Support/AppIcon.png -nt "$ICON_CACHE" ]; then
  echo "Making the icon…"
  SET=build/.icon/AppIcon.iconset
  rm -rf "$SET"; mkdir -p "$SET"
  for s in 16 32 128 256 512; do
    sips -z $s $s Support/AppIcon.png --out "$SET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) Support/AppIcon.png --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$SET" -o "$ICON_CACHE"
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

# Sign with the "Screen Draw Signing" certificate when this Mac has it, so macOS keeps
# Screen Recording permission across rebuilds and updates. Otherwise sign ad hoc.
if security find-identity -p codesigning 2>/dev/null | grep -q '"Screen Draw Signing"'; then
  echo "Signing (Screen Draw Signing)…"
  codesign --force --sign "Screen Draw Signing" "$APP" >/dev/null
else
  echo "Signing (ad hoc)…"
  codesign --force --sign - "$APP" >/dev/null
fi

echo "Opening…"
open "$APP"
echo "Done. Size: $(du -sh "$APP" | cut -f1)"
