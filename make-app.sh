#!/bin/bash
# Build Spatha.app. Signed with the Developer ID so macOS privacy grants
# (Input Monitoring, Accessibility) survive rebuilds.
#   ./make-app.sh            build into build/Spatha.app
#   ./make-app.sh --install  also install to /Applications (quits and relaunches a running copy)
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-0.2.0}"
BUILD="${BUILD:-2}"
IDENTITY="${IDENTITY:-Developer ID Application: No Friction Pty Ltd (Y9K9J83L6L)}"
APP="build/Spatha.app"
AGENT="com.nofriction.spatha.agent"

swift build -c release --product Spatha 2>&1 | grep -E "error|Build" || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Library/LaunchAgents"
cp .build/release/Spatha "$APP/Contents/MacOS/Spatha"
[[ -f icon/AppIcon.icns ]] || ./icon/make-icns.sh
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.nofriction.spatha</string>
  <key>CFBundleName</key><string>Spatha</string>
  <key>CFBundleDisplayName</key><string>Spatha</string>
  <key>CFBundleExecutable</key><string>Spatha</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSInputMonitoringUsageDescription</key><string>Spatha reads your ROG Spatha X's button presses so it can run the actions you assign to them.</string>
  <key>NSAccessibilityUsageDescription</key><string>Spatha sends the shortcuts you assign to your mouse buttons.</string>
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
  <key>BundleProgram</key><string>Contents/MacOS/Spatha</string>
  <key>ProgramArguments</key><array><string>Spatha</string><string>--background</string></array>
  <key>RunAtLoad</key><true/>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOF

codesign --force --options runtime --timestamp=none --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP" && echo "signed: $APP ($VERSION/$BUILD)"

if [[ "${1:-}" == "--install" ]]; then
  DEST="/Applications/Spatha.app"
  pkill -x Spatha 2>/dev/null && sleep 1 || true
  rm -rf "$DEST"
  ditto "$APP" "$DEST"
  echo "installed: $DEST"
  open "$DEST"
fi
