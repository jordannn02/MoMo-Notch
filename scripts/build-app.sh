#!/bin/bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"
export TMPDIR=/tmp
CONFIGURATION="${1:-release}"
PROJECT_CACHE_ID="$(printf '%s' "$PROJECT_DIR" | shasum -a 256 | cut -c 1-12)"
SWIFT_BUILD_DIR="${MOMO_NOTCH_SWIFT_BUILD_DIR:-$HOME/Library/Caches/MoMoNotch/SwiftPM/$PROJECT_CACHE_ID}"
BUILD_ARGS=(--configuration "$CONFIGURATION" --scratch-path "$SWIFT_BUILD_DIR")
if [ -n "${MOMO_NOTCH_BUILD_SYSTEM:-}" ]; then
    BUILD_ARGS+=(--build-system "$MOMO_NOTCH_BUILD_SYSTEM")
fi
swift build "${BUILD_ARGS[@]}"
BINARY_DIR="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"
STAGING_DIR="$(mktemp -d /tmp/momo-notch-package.XXXXXX)"
trap 'rm -rf "$STAGING_DIR"' EXIT
APP_DIR="$STAGING_DIR/MoMo Notch.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BINARY_DIR/MoMoNotch" "$APP_DIR/Contents/MacOS/MoMoNotch"
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
if [ ! -f "$PROJECT_DIR/Resources/AppIcon.icns" ]; then
    swift "$PROJECT_DIR/scripts/generate-icon.swift" "$PROJECT_DIR/Resources"
fi
cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
if [ -d "$PROJECT_DIR/Resources/Licenses" ]; then
    ditto --norsrc "$PROJECT_DIR/Resources/Licenses" "$APP_DIR/Contents/Resources/Licenses"
fi
for RESOURCE_BUNDLE in "$BINARY_DIR"/*.bundle; do
    if [ -d "$RESOURCE_BUNDLE" ]; then
        ditto --norsrc "$RESOURCE_BUNDLE" "$APP_DIR/Contents/Resources/$(basename "$RESOURCE_BUNDLE")"
    fi
done
chmod -R u+w "$APP_DIR"
xattr -cr "$APP_DIR"
SIGNING_IDENTITY="${MOMO_NOTCH_SIGNING_IDENTITY:--}"
if [ "$SIGNING_IDENTITY" = "-" ]; then
    codesign --force --sign - --options runtime --entitlements "$PROJECT_DIR/Resources/MoMoNotch.entitlements" "$APP_DIR"
else
    codesign --force --sign "$SIGNING_IDENTITY" --timestamp --options runtime --entitlements "$PROJECT_DIR/Resources/MoMoNotch.entitlements" "$APP_DIR"
fi
codesign --verify --strict "$APP_DIR"
OUTPUT_DIR="${MOMO_NOTCH_BUILD_DIR:-$HOME/Library/Caches/MoMoNotch/Build}"
mkdir -p "$OUTPUT_DIR"
ARTIFACT_APP="$OUTPUT_DIR/MoMo Notch.app"
ditto --norsrc "$APP_DIR" "$ARTIFACT_APP"
codesign --verify --strict "$ARTIFACT_APP"
printf '%s\n' "$ARTIFACT_APP"
