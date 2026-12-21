#!/bin/zsh
# Builds build/RoomBridge.app (Apple silicon + Intel).
# SIGN_ID="Developer ID Application: …" signs for distribution; without it the app is
# signed ad hoc, for use on this Mac only.
set -euo pipefail
cd "$(dirname "$0")"
APP="build/RoomBridge.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SLICES=()
PIDS=()
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library -target "$ARCH-apple-macos14.4" \
    Sources/*.swift -o "build/RoomBridge-$ARCH" &
  PIDS+=($!)
  SLICES+=("build/RoomBridge-$ARCH")
done
for PID in $PIDS; do wait $PID; done
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/RoomBridge"
rm "${SLICES[@]}"

cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/en.lproj Resources/nl.lproj Resources/AppIcon.icns "$APP/Contents/Resources/"
plutil -lint -s "$APP/Contents/Info.plist" "$APP"/Contents/Resources/*.lproj/*.strings

TIMESTAMP=(--timestamp=none)
[[ -n "${SIGN_ID:-}" ]] && TIMESTAMP=(--timestamp)
codesign --force --options runtime "${TIMESTAMP[@]}" \
  --entitlements Resources/RoomBridge.entitlements --sign "${SIGN_ID:--}" "$APP"
codesign --verify --strict "$APP"
echo "Built: $PWD/$APP"
