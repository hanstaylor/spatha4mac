#!/bin/bash
# Build spatha4mac.app.
#   ./make-app.sh            build into build/spatha4mac.app
#   ./make-app.sh --install  also install to /Applications (quits and relaunches a running copy)
#
# Signing: set IDENTITY to a "Developer ID Application" or "Apple Development" certificate in
# your keychain (`security find-identity -v -p codesigning`). With a stable identity, macOS keeps
# the Input Monitoring / Accessibility grants across rebuilds. Without one the app is signed
# ad hoc, which works but macOS may ask for those permissions again after each rebuild.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-0.2.0}"
BUILD="${BUILD:-2}"
IDENTITY="${IDENTITY:-Developer ID Application: No Friction Pty Ltd (Y9K9J83L6L)}"
if [[ "$IDENTITY" != "-" ]] && ! security find-identity -v -p codesigning 2>/dev/null | grep -qF "\"$IDENTITY\""; then
  echo "note: signing identity \"$IDENTITY\" not found; signing ad hoc (set IDENTITY to use your own)"
  IDENTITY="-"
fi
APP="build/spatha4mac.app"
AGENT="org.nofriction.spatha4mac.agent"

command -v swift >/dev/null || { echo "error: Swift not found. Install Xcode or the Command Line Tools (xcode-select --install)."; exit 1; }
swift build -c release --product spatha4mac
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchAgents"
cp .build/release/spatha4mac "$APP/Contents/MacOS/spatha4mac"
[[ -f icon/AppIcon.icns ]] || ./icon/make-icns.sh
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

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

codesign --force --options runtime --timestamp=none --sign "$IDENTITY" "$APP" 2>&1 | grep -v "replacing existing signature" || true
codesign --verify --strict "$APP" && echo "signed: $APP ($VERSION/$BUILD)"

if [[ "${1:-}" == "--install" ]]; then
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
