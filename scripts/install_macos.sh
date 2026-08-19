#!/bin/zsh
set -euo pipefail

ROOT=${0:a:h:h}
SOURCE="$ROOT/dist/rw-speech-transcribe.app"
APPLICATIONS="$HOME/Applications"
DESTINATION="$APPLICATIONS/rw-speech-transcribe.app"
SHORTCUT="$HOME/Desktop/rw-speech-transcribe.app"
OLD_LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.rubalwanchoo.rw-speech-transcribe.plist"

if [[ ! -d "$SOURCE" ]]; then
  echo "Build the app first: scripts/build_macos.sh" >&2
  exit 1
fi

pkill -f "/Applications/rw-speech-transcribe.app/Contents/MacOS/rw-speech-transcribe" \
  2>/dev/null || true
pkill -f "rw_speech_transcribe.app" 2>/dev/null || true
launchctl bootout "gui/$(id -u)/com.rubalwanchoo.rw-speech-transcribe" \
  2>/dev/null || true
rm -f "$OLD_LAUNCH_AGENT"
rm -rf \
  "$HOME/Library/Application Support/rw-speech-transcribe/runtime" \
  "$HOME/Library/Logs/rw-speech-transcribe"
rm -f \
  "$HOME/Library/Application Support/rw-speech-transcribe/rw-speech-transcribe.lock" \
  "$HOME/Library/Caches/rw-speech-transcribe/models/ggml-large-v3-turbo-q5_0.bin"

mkdir -p "$APPLICATIONS"
rm -rf "$DESTINATION"
ditto "$SOURCE" "$DESTINATION"
rm -f "$SHORTCUT"
ln -s "$DESTINATION" "$SHORTCUT"
open "$DESTINATION"

echo "Installed native app at $DESTINATION"
echo "Created Desktop shortcut $SHORTCUT"
