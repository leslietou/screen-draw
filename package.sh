#!/usr/bin/env bash
# Builds a universal (Apple silicon + Intel) Screen Draw.app and zips it for a GitHub release.
# Output: build/ScreenDraw-<version>.zip
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Support/Info.plist)"
OUT="build/release"
APP="$OUT/ScreenDraw.app"
ZIP="build/ScreenDraw-$VERSION.zip"

for ARCH in arm64 x86_64; do
  echo "Building for ${ARCH}…"
  swift build -c release --product ScreenDraw --triple "$ARCH-apple-macosx13.0" 2>&1 | grep -Ev "^warning: 'screen-draw'" || true
done
ARM=".build/arm64-apple-macosx/release/ScreenDraw"
X86=".build/x86_64-apple-macosx/release/ScreenDraw"
[ -x "$ARM" ] && [ -x "$X86" ] || { echo "Build failed."; exit 1; }

echo "Making the icon…"
SET=build/.icon/AppIcon.iconset
rm -rf "$SET"; mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s Support/AppIcon.png --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Support/AppIcon.png --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o build/.icon/AppIcon.icns

echo "Assembling ${APP}…"
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$ARM" "$X86" -output "$APP/Contents/MacOS/ScreenDraw"
strip -x "$APP/Contents/MacOS/ScreenDraw" 2>/dev/null || true
cp Support/Info.plist "$APP/Contents/Info.plist"
cp build/.icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Sign with the "Screen Draw Signing" certificate when this Mac has it, so macOS keeps
# Screen Recording permission across rebuilds and updates. Otherwise sign ad hoc.
if security find-identity -p codesigning 2>/dev/null | grep -q '"Screen Draw Signing"'; then
  echo "Signing (Screen Draw Signing)…"
  codesign --force --sign "Screen Draw Signing" "$APP" >/dev/null
else
  echo "Signing (ad hoc)…"
  codesign --force --sign - "$APP" >/dev/null
fi

echo "Zipping…"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Done: $ZIP ($(du -h "$ZIP" | cut -f1)), $(lipo -archs "$APP/Contents/MacOS/ScreenDraw")"
