<img src="docs/icon.png" width="128" alt="">

# RoomBridge

Play the sound of one Mac app on several AirPlay speakers at once. [Nederlands](README.nl.md)

For example, play music from Spotify on your Mac on several AirPlay speakers around the house. The Spotify app for Mac can't do this by itself: there you can only play to one AirPlay speaker at a time.

RoomBridge captures the sound of the app you choose, offers it as a stream on your own Mac and lets the Music app play it. Music can send to more than one speaker at a time.

<img src="docs/screenshot.png" width="320" alt="The RoomBridge window with a source app and three speakers">

## Requirements

- macOS 14.4 or later, Apple silicon or Intel
- The Music app that comes with macOS (no subscription needed)
- One or more AirPlay speakers

## Install

1. Download `RoomBridge-1.0.0.zip` from the [Releases page](https://github.com/stefan3189/RoomBridge/releases/latest) and open it.
2. Drag RoomBridge to Applications and open it. macOS blocks it the first time, because this version is not notarized by Apple. Close the message.
3. Go to System Settings → Privacy & Security, scroll down to the message about RoomBridge and click **Open Anyway**. You only need to do this once per version.

Only do this for a copy from this repository. You can also build the app yourself, which avoids the warning. You need the Xcode Command Line Tools with Swift 6 or later:

```bash
./build.sh
```

## Use

1. Open RoomBridge.
2. Play something in the app you want to hear, and choose that app under **Sound from**.
3. Click **Start** and tick your speakers.

The first time, macOS asks permission to record system audio and to control Music. Both are needed. You can change them in System Settings → Privacy & Security.

## Good to know

- The speakers run a few seconds behind, so RoomBridge suits music, not video or calls.
- Safari cannot be chosen, because macOS plays its sound through a shared system process. Other browsers have separate entries.
- If you restart the source app, RoomBridge reconnects by itself.
- RoomBridge stores no audio and contacts no server on the internet. See [PRIVACY.md](PRIVACY.md).

## Develop

The code is plain Swift without dependencies. The tests need no speakers or permissions:

```bash
./test.sh
```

Bug reports and pull requests are welcome. See [docs/RELEASING.md](docs/RELEASING.md) for making a release.

## Legal

Released under the [MIT license](LICENSE). The icon is original artwork, drawn by `scripts/make-icon.swift`.

RoomBridge is for personal use. It does not record, download or remove copy protection. You are responsible for following the terms of the service you listen to; public playback usually needs a separate licence.

AirPlay, Apple Music, Mac, macOS and Safari are trademarks of Apple Inc., registered in the U.S. and other countries and regions. Spotify is a trademark of Spotify AB. RoomBridge is an independent app and is not affiliated with or endorsed by Apple Inc. or any music service.
