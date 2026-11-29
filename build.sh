#!/bin/bash
# Builds macXplorer.app into ./build.
#
#   ./build.sh                 build for this Mac's architecture (detected with `uname -m`)
#   ./build.sh --universal     build one app for both Apple Silicon and Intel
#   ./build.sh --install       also copy the app to /Applications (combine with --universal if you like)
set -euo pipefail
cd "$(dirname "$0")"

INSTALL=0
UNIVERSAL=0
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        --universal) UNIVERSAL=1 ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

# Builds the release binary for one architecture, each in its own scratch dir so switching
# architectures doesn't confuse SwiftPM. Sets BUILT to the binary path.
build_arch() {
    local scratch=".build/$1"
    swift build -c release --arch "$1" --scratch-path "$scratch"
    BUILT="$(swift build -c release --arch "$1" --scratch-path "$scratch" --show-bin-path)/macXplorer"
}

if [[ $UNIVERSAL == 1 ]]; then
    # Multi-arch `swift build` needs full Xcode, so build each slice and merge them with lipo.
    echo "→ Building universal (arm64 + x86_64)"
    build_arch arm64;  ARM="$BUILT"
    build_arch x86_64; X86="$BUILT"
    BIN="build/macXplorer-universal"
    mkdir -p build
    lipo -create "$ARM" "$X86" -output "$BIN"
else
    case "$(uname -m)" in
        arm64) ARCH=arm64 ;;
        x86_64) ARCH=x86_64 ;;
        *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
    esac
    echo "→ Building for $ARCH"
    build_arch "$ARCH"
    BIN="$BUILT"
fi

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
if [[ $UNIVERSAL == 1 ]]; then rm -f "$BIN"; fi

codesign --force --deep --sign - "$APP"
echo "✔ $APP hazır ($(lipo -archs "$APP/Contents/MacOS/macXplorer"))"

if [[ $INSTALL == 1 ]]; then
    rm -rf "/Applications/macXplorer.app"
    cp -R "$APP" /Applications/
    echo "✔ /Applications/macXplorer.app kuruldu"
fi
