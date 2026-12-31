# Speak

Speak is a macOS app that turns speech into text and pastes it at your cursor. Transcription runs locally on your Mac using [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR).

## Overlays

While you dictate, Speak shows a live transcript in either the Dynamic Notch at the top of the screen or the Minimal Bottom Pill above the Dock. You can switch between them in Settings.

![Speak demo](assets/demo.gif)

## Shortcuts

| Key | Action |
| --- | --- |
| Hold `fn` | Record while held, paste on release |
| Double-tap `fn` | Record hands-free, tap `fn` again to finish and paste |
| `Esc` | Cancel the recording |

Transcriptions stay on the clipboard by default, so you can press `⌘V` if no text field was focused.

## Requirements

- Apple Silicon Mac with macOS 14 or later
- Xcode Command Line Tools with the macOS 26 SDK or later
- Rust and Cargo

## Build

```bash
./scripts/build-app.sh
open dist/Speak.app
```

`./scripts/run.sh` launches the app and builds it first if needed. Pass `--rebuild` after changing the source.

To run the tests, build the app once, then run `swift test`.

## First-run setup

1. Allow Microphone access when prompted.
2. Turn on Speak in System Settings -> Privacy & Security -> Accessibility. This is needed to detect `fn` and paste text.
3. Set System Settings -> Keyboard -> Press Globe key to -> Do Nothing, so `fn` doesn't open the Emoji picker.

## Models

Models are downloaded on demand from [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) into `~/Library/Application Support/Speak/models/`. The default pack covers English, Russian, and Ukrainian. Other language packs are available in Settings.

## Credits

- [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) for speech recognition, Apache-2.0. A copy of its source is in `vendor/tinyasr`.
- [Silero VAD](https://github.com/snakers4/silero-vad) for voice activity detection, MIT.

## License

MIT. See [LICENSE](LICENSE).
