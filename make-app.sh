#!/bin/bash
# Build spatha4mac.app.
#   ./make-app.sh            build into build/spatha4mac.app
#   ./make-app.sh --install  also install to /Applications (quits and relaunches a running copy)
#   ./make-app.sh --dist     release build: universal (Apple silicon + Intel), Developer ID signed,
#                            notarized and stapled, zipped to dist/spatha4mac-<version>.zip
#
# --dist needs a "Developer ID Application" certificate and notarytool credentials stored in the
# keychain (xcrun notarytool store-credentials <profile> ...); set NOTARY_PROFILE to that profile.
#
# Signing: set IDENTITY to a "Developer ID Application" or "Apple Development" certificate in
# your keychain (`security find-identity -v -p codesigning`). With a stable identity, macOS keeps
# the Input Monitoring / Accessibility grants across rebuilds. Without one the app is signed
# ad hoc, which works but macOS may ask for those permissions again after each rebuild.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-0.3.2}"
BUILD="${BUILD:-5}"
IDENTITY="${IDENTITY:-Developer ID Application: No Friction Pty Ltd (Y9K9J83L6L)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-ideation-notary}"
MODE="${1:-}"
if [[ "$IDENTITY" != "-" ]] && ! security find-identity -v -p codesigning 2>/dev/null | grep -qF "\"$IDENTITY\""; then
  [[ "$MODE" == "--dist" ]] && { echo "error: --dist needs the Developer ID identity \"$IDENTITY\" (set IDENTITY)"; exit 1; }
  echo "note: signing identity \"$IDENTITY\" not found; signing ad hoc (set IDENTITY to use your own)"
  IDENTITY="-"
fi
if [[ "$MODE" == "--dist" ]] && ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  echo "error: notary profile \"$NOTARY_PROFILE\" not found or invalid (set NOTARY_PROFILE)"; exit 1
fi
APP="build/spatha4mac.app"
AGENT="org.nofriction.spatha4mac.agent"

command -v swift >/dev/null || { echo "error: Swift not found. Install Xcode or the Command Line Tools (xcode-select --install)."; exit 1; }
if [[ "$MODE" == "--dist" ]]; then
  swift build -c release --product spatha4mac --arch arm64 --arch x86_64
  BIN="$(swift build -c release --product spatha4mac --arch arm64 --arch x86_64 --show-bin-path)/spatha4mac"
else
  swift build -c release --product spatha4mac
  BIN=.build/release/spatha4mac
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchAgents"
cp "$BIN" "$APP/Contents/MacOS/spatha4mac"
[[ -f icon/AppIcon.icns ]] || ./icon/make-icns.sh
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>org.nofriction.spatha4mac</string>
  <key>CFBundleName</key><string>spatha4mac</string>
  <key>CFBundleDisplayName</key><string>spatha4mac</string>
  <key>CFBundleExecutable</key><string>spatha4mac</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSInputMonitoringUsageDescription</key><string>spatha4mac reads your ROG Spatha X's button presses so it can run the actions you assign to them.</string>
  <key>NSAccessibilityUsageDescription</key><string>spatha4mac sends the shortcuts you assign to your mouse buttons.</string>
</dict>
</plist>
EOF

# Start at login (registered from the app via SMAppService.agent): launches into the menu bar only.
cat > "$APP/Contents/Library/LaunchAgents/$AGENT.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${AGENT}</string>
  <key>BundleProgram</key><string>Contents/MacOS/spatha4mac</string>
  <key>ProgramArguments</key><array><string>spatha4mac</string><string>--background</string></array>
  <key>RunAtLoad</key><true/>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOF

TIMESTAMP="--timestamp=none"
[[ "$MODE" == "--dist" ]] && TIMESTAMP="--timestamp"      # notarization needs a secure timestamp
codesign --force --options runtime $TIMESTAMP --sign "$IDENTITY" "$APP" 2>&1 | grep -v "replacing existing signature" || true
codesign --verify --strict "$APP" && echo "signed: $APP ($VERSION/$BUILD)"

if [[ "$MODE" == "--dist" ]]; then
  mkdir -p dist
  ZIP="dist/spatha4mac-${VERSION}.zip"
  rm -f "$ZIP"
  ditto -c -k --norsrc --noextattr --noacl --keepParent "$APP" "$ZIP"
  echo "submitting to Apple's notary service (usually 1-5 minutes)..."
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --norsrc --noextattr --noacl --keepParent "$APP" "$ZIP"
  spctl --assess --type execute --verbose=2 "$APP"
  echo "release: $ZIP (signed, notarized, stapled)"
fi

if [[ "$MODE" == "--install" ]]; then
  DEST="/Applications/spatha4mac.app"
  pkill -x spatha4mac 2>/dev/null && sleep 1 || true
  # the app used to be Spatha.app (com.nofriction.spatha); remove it and its login agent
  if [[ -d /Applications/Spatha.app ]]; then
    pkill -x Spatha 2>/dev/null && sleep 1 || true
    launchctl bootout "gui/$(id -u)/com.nofriction.spatha.agent" 2>/dev/null || true
    rm -rf /Applications/Spatha.app
    echo "removed old /Applications/Spatha.app"
  fi
  rm -rf "$DEST"
  ditto "$APP" "$DEST"
  echo "installed: $DEST"
  open "$DEST"
fi
