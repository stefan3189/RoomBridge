#!/bin/zsh
# Makes build/RoomBridge-<version>.dmg: signed with Developer ID, notarized and stapled.
#
# One-time setup (see docs/RELEASING.md):
#   1. a "Developer ID Application" certificate in your keychain
#   2. xcrun notarytool store-credentials roombridge
set -euo pipefail
cd "$(dirname "$0")/.."
PROFILE="${NOTARY_PROFILE:-roombridge}"
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)}"
[[ "$SIGN_ID" == "Developer ID Application: "* ]] || { echo "No Developer ID Application certificate found; see docs/RELEASING.md" >&2; exit 1; }
export SIGN_ID

./test.sh
./build.sh
VERSION=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
DMG="build/RoomBridge-$VERSION.dmg"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/RoomBridge.app LICENSE "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname RoomBridge -srcfolder "$STAGE" -format UDZO "$DMG"
codesign --sign "$SIGN_ID" --timestamp "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"
shasum -a 256 "$DMG"
