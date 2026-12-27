#!/usr/bin/env bash
# Build Lune for internal TestFlight testers, check the package, and upload it only when asked.
#
#   scripts/testflight.sh <build-number> [--upload]
#
# Archive (Release, APP_STORE) -> export a signed .pkg -> check the app inside -> upload.
# Output: build/testflight/export/Lune.pkg.
#
# Needs: "Apple Distribution" and "Mac Installer Distribution" certificates for team
# 627Y9R25T5 in an unlocked keychain, the installed provisioning profile "Lune Mac App
# Store", xcodegen, and Lune/Config/Secrets.swift. --upload also needs ASC_KEY_PATH,
# ASC_KEY_ID and ASC_ISSUER_ID for an App Store Connect API key.
set -euo pipefail

fail() { echo "$*" >&2; exit 1; }

BUILD_NUMBER=${1:-}
UPLOAD=${2:-}
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] && [ $# -le 2 ] || fail "Usage: scripts/testflight.sh <build-number> [--upload]"
case "$UPLOAD" in
  "") ;;
  --upload)
    [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ] || fail "Set ASC_KEY_ID and ASC_ISSUER_ID to upload."
    [[ "${ASC_KEY_PATH:-}" = /* && -f "$ASC_KEY_PATH" ]] || fail "ASC_KEY_PATH must be the full path of the key file." ;;
  *) fail "Unknown option: $UPLOAD" ;;
esac

cd "$(dirname "$0")/.."
TEAM_ID=627Y9R25T5
BUNDLE_ID=com.sahil.lune
BUILD="$PWD/build/testflight"
ARCHIVE="$BUILD/Lune.xcarchive"
EXPORT="$BUILD/export"

# Homebrew's rsync makes xcodebuild -exportArchive fail with "Copy failed".
export PATH="/usr/bin:$PATH"

[ -f Lune/Config/Secrets.swift ] || fail "Missing Lune/Config/Secrets.swift (copy Secrets.swift.template and fill in Last.fm keys)."
for name in apiKey apiSecret; do
  value=$(sed -nE "s/.*static let $name *= *\"([^\"]*)\".*/\1/p" Lune/Config/Secrets.swift | head -n1)
  case "$value" in
    ""|YOUR_*_HERE) fail "Secrets.swift has no real Last.fm $name." ;;
  esac
done

rm -rf "$BUILD"
mkdir -p "$BUILD"

echo "==> Generating project"
xcodegen generate --quiet

echo "==> Archiving build $BUILD_NUMBER"
xcodebuild archive \
  -project Lune.xcodeproj -scheme Lune -configuration Release \
  -archivePath "$ARCHIVE" -destination "generic/platform=macOS" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" SWIFT_ACTIVE_COMPILATION_CONDITIONS=APP_STORE \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Distribution" \
  PROVISIONING_PROFILE_SPECIFIER="Lune Mac App Store" -quiet

echo "==> Exporting"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" -exportPath "$EXPORT" \
  -exportOptionsPlist ExportOptions-TestFlight.plist -quiet

echo "==> Checking the package"
PKG="$EXPORT/Lune.pkg"
pkgutil --check-signature "$PKG"
pkgutil --expand-full "$PKG" "$BUILD/expanded"
APP=$(find "$BUILD/expanded" -type d -name Lune.app -prune)
[ -d "$APP" ] || fail "Expected exactly one Lune.app in the package."
codesign --verify --deep --strict "$APP"
[ -f "$APP/Contents/embedded.provisionprofile" ] || fail "The app has no embedded provisioning profile."

ENTITLEMENTS="$BUILD/entitlements.plist"
codesign -d --entitlements - --xml "$APP" >"$ENTITLEMENTS" 2>/dev/null || fail "Couldn't read the app's entitlements."
expect() { # <file> <key> <value>
  local found
  found=$(/usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true)
  [ "$found" = "$3" ] || fail "$2 is '$found', expected '$3'."
}
expect "$ENTITLEMENTS" com.apple.security.app-sandbox true
expect "$ENTITLEMENTS" com.apple.application-identifier "$TEAM_ID.$BUNDLE_ID"
expect "$ENTITLEMENTS" keychain-access-groups:0 "$TEAM_ID.$BUNDLE_ID"
expect "$APP/Contents/Info.plist" CFBundleIdentifier "$BUNDLE_ID"
expect "$APP/Contents/Info.plist" CFBundleVersion "$BUILD_NUMBER"
expect "$APP/Contents/Info.plist" LSApplicationCategoryType public.app-category.music
[ -f "$APP/Contents/Resources/container-migration.plist" ] || fail "The app has no container-migration.plist."
# The payment link must be compiled out of App Store builds.
if LC_ALL=C grep -qa "pay.ziina.com" "$APP/Contents/MacOS/Lune"; then
  fail "The app still has the payment link: APP_STORE wasn't defined."
fi
echo "OK: $PKG"

if [ "$UPLOAD" = --upload ]; then
  echo "==> Uploading for internal testing"
  cp ExportOptions-TestFlight.plist "$BUILD/upload.plist"
  /usr/libexec/PlistBuddy -c "Set :destination upload" "$BUILD/upload.plist"
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE" -exportPath "$BUILD/upload" \
    -exportOptionsPlist "$BUILD/upload.plist" \
    -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" \
    -authenticationKeyIssuerID "$ASC_ISSUER_ID"
fi
