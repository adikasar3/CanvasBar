#!/bin/bash
# Builds a Release copy of CanvasBar and packages it for sharing.
#   ./scripts/package.sh
# Output: build/dist/CanvasBar.dmg and build/dist/CanvasBar.zip
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD="build"
APP="$BUILD/dd/Build/Products/Release/CanvasBar.app"
DIST="$BUILD/dist"
STAGE="$BUILD/dmg"

rm -rf "$DIST" "$STAGE"
mkdir -p "$DIST" "$STAGE"

echo "Building Release…"
# Xcode normally adds a debugging entitlement. Turning that off also drops the
# sandbox, so the full list comes from Release.entitlements instead.
xcodebuild -project CanvasBar.xcodeproj -scheme CanvasBar -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$BUILD/dd" -quiet \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    CODE_SIGN_ENTITLEMENTS=scripts/Release.entitlements build

# Zip with ditto so the code signature and app bundle stay intact.
ditto -c -k --keepParent "$APP" "$DIST/CanvasBar.zip"

# Disk image with an Applications shortcut to drag onto.
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "CanvasBar" -srcfolder "$STAGE" -ov -format UDZO "$DIST/CanvasBar.dmg"
rm -rf "$STAGE"

echo "Done:"
ls -lh "$DIST"
