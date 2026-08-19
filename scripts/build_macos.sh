#!/bin/zsh
set -euo pipefail

ROOT=${0:a:h:h}
cd "$ROOT"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "Apple Command Line Tools must be installed first." >&2
  exit 1
fi

swift build -c release --product rw-speech-transcribe

APP="$ROOT/dist/rw-speech-transcribe.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/.build/release/rw-speech-transcribe" "$APP/Contents/MacOS/"
cp "$ROOT/Assets/rw-speech-transcribe.icns" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDisplayName</key><string>rw-speech-transcribe</string>
  <key>CFBundleExecutable</key><string>rw-speech-transcribe</string>
  <key>CFBundleIconFile</key><string>rw-speech-transcribe.icns</string>
  <key>CFBundleIdentifier</key><string>com.rubalwanchoo.rw-speech-transcribe</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>rw-speech-transcribe</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key>
  <string>rw-speech-transcribe records only when Control-R is pressed and transcribes locally.</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
echo "Built native app: $APP"
