#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_ROOT="${CM_BUILD_DIR:-$ROOT_DIR}"
DERIVED_DATA="$BUILD_ROOT/build"
PROJECT="$ROOT_DIR/MENNTALISTConnect.xcodeproj"
SCHEME="MENNTALISTConnect"
APP_PATH="$DERIVED_DATA/Build/Products/Release-iphoneos/MENNTALISTConnect.app"
OUTPUT_IPA="$BUILD_ROOT/MENNTALISTConnect-Native-2.0.1-unsigned.ipa"

cd "$ROOT_DIR"
mkdir -p "$BUILD_ROOT"

set -o pipefail
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY='' \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  build 2>&1 | tee "$BUILD_ROOT/xcodebuild.log"

test -d "$APP_PATH"
# Verify the actual built Info.plist, not just the source.
test "$(/usr/libexec/PlistBuddy -c 'Print :NSAppTransportSecurity:NSExceptionDomains:208.123.185.184:NSExceptionAllowsInsecureHTTPLoads' "$APP_PATH/Info.plist")" = true
EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP_PATH/Info.plist")"
test -s "$APP_PATH/$EXECUTABLE"
FILE_INFO="$(file "$APP_PATH/$EXECUTABLE")"
echo "=== APP EXECUTABLE ==="
echo "$FILE_INFO"
case "$FILE_INFO" in *arm64*) ;; *) echo "ERROR: app executable is not arm64" >&2; exit 1 ;; esac

PKG_DIR="$(mktemp -d)"
trap 'rm -rf "$PKG_DIR"' EXIT
mkdir -p "$PKG_DIR/Payload"
ditto "$APP_PATH" "$PKG_DIR/Payload/MENNTALISTConnect.app"
rm -f "$OUTPUT_IPA"
(cd "$PKG_DIR" && /usr/bin/zip -qry "$OUTPUT_IPA" Payload)
unzip -tq "$OUTPUT_IPA"
echo "=== IPA READY ==="
ls -lh "$OUTPUT_IPA"
