#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="${1:-$HOME/Library/Caches/MoMoNotch/Build/MoMo Notch.app}"
codesign --verify --strict "$APP_PATH"
STAGING_DIR="$(mktemp -d /tmp/momo-notch-dmg.XXXXXX)"
trap 'rm -rf "$STAGING_DIR"' EXIT
ditto --norsrc "$APP_PATH" "$STAGING_DIR/MoMo Notch.app"
ln -s /Applications "$STAGING_DIR/Applications"
mkdir -p "$PROJECT_DIR/artifacts"
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
hdiutil create -volname "MoMo Notch" -srcfolder "$STAGING_DIR" -ov -format UDZO "$PROJECT_DIR/artifacts/MoMo-Notch-$APP_VERSION-$(uname -m).dmg"
