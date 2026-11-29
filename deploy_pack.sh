#!/bin/bash
# Builds macXplorer.app and packs it into a zip ready to attach to a GitHub release.
#
#   ./deploy_pack.sh              build for this Mac's architecture → build/macXplorer-<version>-<arch>.zip
#   ./deploy_pack.sh --universal  Apple Silicon + Intel           → build/macXplorer-<version>-universal.zip
#
# The version comes from CFBundleShortVersionString in Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh "$@"

APP="build/macXplorer.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
ARCHS="$(lipo -archs "$APP/Contents/MacOS/macXplorer")"
case "$ARCHS" in
    *" "*) SUFFIX="universal" ;;
    *) SUFFIX="$ARCHS" ;;
esac

ZIP="build/macXplorer-$VERSION-$SUFFIX.zip"
rm -f "$ZIP"
# ditto (not zip) keeps the bundle's code signature, permissions and extended attributes intact.
ditto -c -k --keepParent "$APP" "$ZIP"

echo "✔ $ZIP ($(du -h "$ZIP" | cut -f1))"
