#!/usr/bin/env bash
# Builds MUBDT.app in ./build. macOS ties Screen Recording / Accessibility permissions to
# the app's signature: set SIGN_IDENTITY to a stable certificate to keep them across rebuilds
# (with ad-hoc signing you may need to toggle the permissions again after each build).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product MUBDT
APP=build/MUBDT.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/MUBDT" "$APP/Contents/MacOS/MUBDT"
cp Resources/Info.plist "$APP/Contents/Info.plist"

codesign --force --deep --sign "${SIGN_IDENTITY:--}" "$APP"
echo "OK: $APP"
