#!/bin/bash
# Builds macXplorer.app into ./build. Use `./build.sh --install` to also copy it to /Applications.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN=".build/release/macXplorer"
APP="build/macXplorer.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/macXplorer"
cp Resources/Info.plist "$APP/Contents/Info.plist"

ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
"$BIN" --export-iconset "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

codesign --force --deep --sign - "$APP"
echo "✔ $APP hazır"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/macXplorer.app"
    cp -R "$APP" /Applications/
    echo "✔ /Applications/macXplorer.app kuruldu"
fi
