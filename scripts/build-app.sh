#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/VoiceMonkeyMenu"
APP="$HOME/Applications/VM Alexa.app"
ICON_SRC="Sources/VoiceMonkeyMenu/Resources/AppIcon.png"
MENU_ICON_SRC="Sources/VoiceMonkeyMenu/Resources/MenuBarIcon.png"
FONT_SRC="Sources/VoiceMonkeyMenu/Resources/Fonts"
PHOSPHOR_BUNDLE="$(find "$BIN_DIR" -name 'PhosphorSwift_PhosphorSwift.bundle' -print -quit)"

if [[ ! -x "$BIN" ]]; then
  echo "Build did not produce $BIN" >&2
  exit 1
fi

if [[ -z "$PHOSPHOR_BUNDLE" || ! -d "$PHOSPHOR_BUNDLE" ]]; then
  echo "Build did not produce PhosphorSwift_PhosphorSwift.bundle" >&2
  exit 1
fi

killall VoiceMonkeyMenu 2>/dev/null || true
sleep 0.3

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fonts"
cp "$BIN" "$APP/Contents/MacOS/VoiceMonkeyMenu"
cp packaging/Info.plist "$APP/Contents/Info.plist"
cp -R "$FONT_SRC/." "$APP/Contents/Resources/Fonts/"
cp -R "$PHOSPHOR_BUNDLE" "$APP/Contents/Resources/"

if [[ -f "$ICON_SRC" ]]; then
  cp "$ICON_SRC" "$APP/Contents/Resources/AppIcon.png"
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$ICON_SRC" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$ICON_SRC" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$(dirname "$ICONSET")"
fi

if [[ -f "$MENU_ICON_SRC" ]]; then
  cp "$MENU_ICON_SRC" "$APP/Contents/Resources/MenuBarIcon.png"
fi

codesign --force --sign - "$APP/Contents/Resources/PhosphorSwift_PhosphorSwift.bundle"
codesign --force --deep --sign - "$APP"

echo "Installed $APP"
