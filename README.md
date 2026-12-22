# Barline

A metronome for iPhone and iPad with a mixable click. The accent, the beat,
eighths, triplets and sixteenths each have their own level, so you can blend
subdivisions under the beat (quiet triplets under quarter notes, for example)
instead of picking one.

<p align="center">
  <img src="docs/screenshots/ipad-landscape.png" width="573" alt="Barline on an iPad in landscape: a cream needle meter with four beat lamps and a running count at 2:4 beats, a tempo knob and drum counter at 120 BPM, level knobs, memory keys and a red Stop key on a green panel">
  <img src="docs/screenshots/iphone.png" width="199" alt="Barline on an iPhone: the needle meter with beat lamps and a running count at 3:4 beats, a tempo knob and drum counter at 96 BPM, level knobs, memory keys and a red Stop key">
</p>

## Features

- 30–250 BPM by nudges (±1, ±10), tap tempo, or typed entry
- 1–50 beats per bar, with an optional accent on the downbeat and a running
  beat count
- Separate levels for accent, beat, 8th, triplet and 16th, plus master
- 8 memory slots for tempo, beats, accent and levels
- Hardware-keyboard shortcuts on iPad: Space start/stop, ↑↓ ±1 BPM, ←→ ±10,
  T tap, A accent, M mute, W write, 1–8 memory, Esc cancel
- Sample-accurate timing: the renderer counts in samples, and tests check
  onset positions over 10 simulated minutes for zero drift
- Keeps playing when the screen locks or the app is in the background, and
  mixes with other audio so you can play along with a recording
- Restores your last setup on launch
- Collects no data: no accounts, analytics or network access

## Known limits

- A phone call or a similar interruption stops playback, and it does not
  resume by itself. Press Start again.

## Requirements

- Xcode 27.3 or later
- iOS / iPadOS 27.3 or later

## Build and test

Simulator builds and tests need no signing setup:

```bash
xcodebuild -project Barline.xcodeproj -scheme Barline \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Or open `Barline.xcodeproj` and press ⌘U.

### Running on your own device

Signing settings live in a git-ignored file, so your team ID never lands in
the repository.

1. Copy `Config/Signing.xcconfig.example` to `Config/Signing.xcconfig`.
2. Set `DEVELOPMENT_TEAM` to your team ID and `BUNDLE_ID_PREFIX` to a
   reverse-DNS prefix you control (the bundle ID becomes `<prefix>.barline`).
3. Build and install, replacing `<device id>` with an Identifier from
   `xcrun devicectl list devices`:

   ```bash
   xcodebuild -project Barline.xcodeproj -scheme Barline -configuration Debug \
     -xcconfig Config/Signing.xcconfig -destination 'id=<device id>' \
     -derivedDataPath build -allowProvisioningUpdates build
   xcrun devicectl device install app --device <device id> \
     build/Build/Products/Debug-iphoneos/Barline.app
   ```

Building to a device from inside Xcode works too: pick your team under
Signing & Capabilities. Xcode then writes your team ID (and any bundle-ID
change) into `Barline.xcodeproj/project.xcproj`, so leave those lines out of
your commits.

## Project layout

| Path | What it holds |
|---|---|
| `Barline/Audio/` | Real-time engine: click pattern, sample-counting renderer, lock-free beat queue, `AVAudioEngine` and session handling, click synthesis |
| `Barline/Model/` | `MetronomeModel` (observable state and intents), persistence, tap tempo, beat-indicator timing, tempo entry |
| `Barline/UI/` | The panel UI: theme, components (meter, knobs, keys, drum counter), compact and wide layouts, About sheet |
| `BarlineTests/` | Swift Testing suites for the renderer, model and helpers |
| `Config/` | Signing settings template |
| `scripts/` | `make-icon.swift`, which draws the app icon |

Code on the audio render thread does no allocation, locking, logging or
actor hops; parameters reach it through atomics, and beat events come back
through a single-producer, single-consumer ring buffer.

The click sounds are synthesized in `Barline/Audio/ClickSamples.swift`
(decaying sine partials plus a short noise transient), so the repository
contains no recorded audio.

## License

[MIT](LICENSE)
