#!/bin/bash
# Sign a staged release, notarize both the app and DMG, then verify locally.
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
: "${MOMO_NOTCH_SIGNING_IDENTITY:?Set a Developer ID Application identity}"
: "${MOMO_NOTCH_NOTARY_PROFILE:?Set a notarytool Keychain profile}"
SOURCE_APP="${1:?Usage: scripts/notarize-release.sh /path/to/MoMo\ Notch.app}"
OUTPUT_DIR="${MOMO_NOTCH_RELEASE_DIR:-$PROJECT_DIR/artifacts}"
mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
# Check authentication before changing artifacts. Credentials stay in Keychain.
xcrun notarytool history --keychain-profile "$MOMO_NOTCH_NOTARY_PROFILE" >/dev/null
STAGING_DIR="$(mktemp -d /tmp/momo-notch-notarize.XXXXXX)"
trap 'rm -rf "$STAGING_DIR"' EXIT
APP="$STAGING_DIR/MoMo Notch.app"
ditto --norsrc "$SOURCE_APP" "$APP"
xattr -cr "$APP"
codesign --force --sign "$MOMO_NOTCH_SIGNING_IDENTITY" --timestamp --options runtime \
    --entitlements "$PROJECT_DIR/Resources/MoMoNotch.entitlements" "$APP"
codesign --verify --deep --strict "$APP"
SIGNATURE="$(codesign -dv --verbose=4 "$APP" 2>&1)"
if ! printf '%s\n' "$SIGNATURE" | grep -q '^Authority=Developer ID Application:'; then
    echo 'Release requires a Developer ID Application certificate.' >&2
    exit 1
fi
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
ARCH="$(lipo -archs "$APP/Contents/MacOS/MoMoNotch" | tr ' ' '-')"
NAME="MoMo-Notch-$VERSION-$ARCH"
notarize() {
    local artifact="$1" receipt="$2"
    xcrun notarytool submit "$artifact" --keychain-profile "$MOMO_NOTCH_NOTARY_PROFILE" \
        --wait --output-format json > "$receipt"
    /usr/bin/plutil -extract status raw -o - "$receipt" | grep -qx Accepted
}
ditto -c -k --keepParent "$APP" "$STAGING_DIR/app.zip"
notarize "$STAGING_DIR/app.zip" "$OUTPUT_DIR/$NAME-app-notary.json"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=4 "$APP"
mkdir "$STAGING_DIR/dmg"
ditto --norsrc "$APP" "$STAGING_DIR/dmg/MoMo Notch.app"
ln -s /Applications "$STAGING_DIR/dmg/Applications"
DMG="$STAGING_DIR/$NAME.dmg"
hdiutil create -volname 'MoMo Notch' -srcfolder "$STAGING_DIR/dmg" -format UDZO "$DMG"
codesign --sign "$MOMO_NOTCH_SIGNING_IDENTITY" --timestamp "$DMG"
notarize "$DMG" "$OUTPUT_DIR/$NAME-dmg-notary.json"
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
codesign --verify --strict "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG"
# Only expose the download artifact after all checks pass.
cp "$DMG" "$OUTPUT_DIR/$NAME.dmg"
(cd "$OUTPUT_DIR" && shasum -a 256 "$NAME.dmg" > "$NAME.dmg.sha256")
printf 'Verified release: %s\n' "$OUTPUT_DIR/$NAME.dmg"
