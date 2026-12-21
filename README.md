<img src="docs/icon.png" width="128" alt="">

# RoomBridge

Play the sound of one Mac app on several AirPlay speakers at once. [Nederlands](README.nl.md)

RoomBridge captures the sound of the app you choose, offers it as a stream on your own Mac and lets the Music app play it. Music can send to more than one speaker at a time.

<img src="docs/screenshot.png" width="320" alt="The RoomBridge window with a source app and three speakers">

## Requirements

- macOS 14.4 or later, Apple silicon or Intel
- The Music app that comes with macOS (no subscription needed)
- One or more AirPlay speakers

## Install

Download the disk image from the Releases page and drag RoomBridge to Applications. If there is no release yet, build it yourself. You need the Xcode Command Line Tools with Swift 6 or later:

```bash
./build.sh
```

Then move `build/RoomBridge.app` to Applications. A version you build yourself is signed for use on your own Mac only.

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

AirPlay, Apple Music, Mac, macOS and Safari are trademarks of Apple Inc., registered in the U.S. and other countries and regions. RoomBridge is an independent app and is not affiliated with or endorsed by Apple Inc. or any music service.
