#!/bin/bash
# Installs the latest Screen Draw into /Applications and opens it.
#   curl -fsSL https://screendraw.crispyapps.studio/install.sh | bash
# Source: https://github.com/leslietou/screen-draw
set -euo pipefail

main() {
  local url="https://github.com/leslietou/screen-draw/releases/latest/download/ScreenDraw.zip"
  [ "$(uname)" = "Darwin" ] || { echo "Screen Draw is a Mac app."; exit 1; }

  SD_TMP="$(mktemp -d)"
  trap 'rm -rf "${SD_TMP:-}"' EXIT

  echo "Downloading Screen Draw…"
  curl -fsSL "$url" -o "$SD_TMP/ScreenDraw.zip"
  ditto -x -k "$SD_TMP/ScreenDraw.zip" "$SD_TMP"

  local dest="/Applications"
  if [ ! -w "$dest" ]; then dest="$HOME/Applications"; mkdir -p "$dest"; fi

  # Quit a running copy so it can be replaced.
  osascript -e 'tell application id "com.screendraw.app" to quit' >/dev/null 2>&1 || true
  rm -rf "$dest/ScreenDraw.app"
  ditto "$SD_TMP/ScreenDraw.app" "$dest/ScreenDraw.app"

  # The app isn't notarized by Apple yet, so clear the download flag that would block it.
  xattr -dr com.apple.quarantine "$dest/ScreenDraw.app" 2>/dev/null || true

  echo "Installed to $dest/ScreenDraw.app"
  open "$dest/ScreenDraw.app"
  echo "Press Option-Shift-D to start drawing."
}

main "$@"
