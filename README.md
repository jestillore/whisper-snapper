# Whisper Snapper

<img src="docs/logo.png" width="128" alt="Whisper Snapper logo: a red snapper snapping up sound waves">

A native macOS app for transcribing audio and video on Apple Silicon, built on
[MetalWhisper](https://github.com/vsevolod-oparin/metal-faster-whisper).

## Requirements

- Apple Silicon Mac with macOS 15 or later
- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

## Run

```bash
make run
```

Builds a debug version and opens it. If the app is already open, quit it first, or `make run` only
brings the old copy to the front.

## Build

```bash
make build
```

Creates `build/WhisperSnapper-<version>.dmg`. Open it and drag the app into Applications.

The app is not notarized, so on another Mac the first launch is blocked: right-click the app and
choose **Open**.

## Other commands

| Command | What it does |
|---|---|
| `make test` | Runs the unit tests |
| `make icon` | Regenerates the app icon and `docs/logo.png` |
| `make clean` | Deletes build output and the generated Xcode project |

The first transcription downloads the chosen model (about 1.5–3 GB) to
`~/Library/Caches/MetalWhisper/models/`. Some limitations come from the current library version; see
[docs/KNOWN-ISSUES.md](docs/KNOWN-ISSUES.md).

## Credits

Whisper Snapper is a front end. The transcription engine is
**[MetalWhisper](https://github.com/vsevolod-oparin/metal-faster-whisper)** by
[Vsevolod Oparin](https://github.com/vsevolod-oparin) (MIT License), an Objective-C++ port of
faster-whisper with a Metal backend for Apple Silicon. Thank you for making it available.

MetalWhisper itself builds on:

- [faster-whisper](https://github.com/SYSTRAN/faster-whisper) by SYSTRAN
- [CTranslate2](https://github.com/OpenNMT/CTranslate2) by OpenNMT
- [Whisper](https://github.com/openai/whisper) by OpenAI, the speech recognition models

Full license texts for the bundled libraries are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md)
and in the app under **Help ▸ Third-Party Notices**.

## License

[MIT](LICENSE)
