# Releasing

One-time setup:

1. Join the Apple Developer Program and install a **Developer ID Application** certificate in your keychain.
2. Store your notarization credentials. The command asks for your Apple ID, team ID and an app-specific password:

   ```bash
   xcrun notarytool store-credentials roombridge
   ```

For every release:

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, and update `CHANGELOG.md`.
2. Test with real speakers: both permission dialogs, two or more speakers, volumes after ticking a speaker, restarting the source app, plugging in headphones, Stop and ⌘Q.
3. Build, sign and notarize the disk image:

   ```bash
   ./scripts/release.sh
   ```

4. Open the downloaded disk image on another Mac, then attach it to a GitHub release.

Do not change `CFBundleIdentifier`: macOS would treat RoomBridge as a new app and ask for permission again.
