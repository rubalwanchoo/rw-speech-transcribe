# rw-speech-transcribe

A native macOS menu-bar dictation app written in Swift.

## Use

1. Launch the app from the Desktop or `~/Applications`.
2. Press **Control-R** to start recording.
3. Press **Control-R** again to stop.
4. WhisperKit transcribes speech locally and copies the result to the clipboard.
5. Paste with **Command-V**.

The first transcription downloads the Core ML large-v3 model. Later
transcriptions work offline. Audio and transcripts are never uploaded by this
app.

The global shortcut uses the native macOS hotkey API and does not need
Accessibility permission. Microphone permission is requested by the signed
`rw-speech-transcribe.app`.

## Build and install

Requires macOS 14 or later and Apple Command Line Tools.

```sh
scripts/build_macos.sh
scripts/install_macos.sh
```

The installer places the native app in `~/Applications`, creates a Desktop
shortcut, removes the obsolete Python runtime, and launches the app.

## Development

```sh
swift test
swift run rw-speech-transcribe
```
