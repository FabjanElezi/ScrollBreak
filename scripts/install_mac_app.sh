#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_ROOT="$HOME/Library/Developer/Xcode/DerivedData/ScrollBreak-ReleaseBuild"
DEST_APP="/Applications/ScrollBreak.app"
SAFARI_ENTITLEMENTS="$PROJECT_DIR/ScrollBreak-Mac/Extensions/SafariExtension/SafariExtension.entitlements"

# Prefer an installed Apple Development certificate if available so Safari recognizes the extension.
SIGN_ID=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development:/{print $2; exit}' || true)
if [ -z "${SIGN_ID:-}" ]; then
  SIGN_ID="-"
fi
echo "Using signing identity: $SIGN_ID"

xcodebuild \
  -project "$PROJECT_DIR/ScrollBreak.xcodeproj" \
  -scheme ScrollBreakMac \
  -destination 'platform=macOS,arch=arm64' \
  -configuration Release \
  -derivedDataPath "$BUILD_ROOT" \
  CODE_SIGNING_ALLOWED=NO \
  ONLY_ACTIVE_ARCH=YES \
  build

BUILT_APP="$BUILD_ROOT/Build/Products/Release/ScrollBreakMac.app"
rm -rf "$DEST_APP"
ditto --noextattr --noqtn "$BUILT_APP" "$DEST_APP"
xattr -cr "$DEST_APP" 2>/dev/null || true

codesign --force --sign "$SIGN_ID" "$DEST_APP/Contents/MacOS/ScrollBreakNativeHost"
codesign --force --sign "$SIGN_ID" --entitlements "$SAFARI_ENTITLEMENTS" "$DEST_APP/Contents/PlugIns/ScrollBreakSafariExtension.appex"
codesign --force --sign "$SIGN_ID" "$DEST_APP"

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R -trusted "$DEST_APP"
pluginkit -a "$DEST_APP/Contents/PlugIns/ScrollBreakSafariExtension.appex" || true

echo "INSTALLED_STANDALONE_APP=$DEST_APP"
ls -la "$DEST_APP/Contents/Resources/AppIcon.icns"
