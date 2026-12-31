#!/bin/bash
# Builds dist/Gesto.app. Set GESTO_SIGN_IDENTITY to sign with a real identity instead of ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN=$(swift build -c release --show-bin-path)

APP=dist/Gesto.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Gesto" "$APP/Contents/MacOS/Gesto"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/palm.svg Resources/palm-off.svg "$APP/Contents/Resources/"
swift scripts/make-icon.swift Resources/AppIcon.svg "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign "${GESTO_SIGN_IDENTITY:--}" --identifier local.gesto "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"
