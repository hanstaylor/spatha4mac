#!/bin/bash
# Render icon-1024.png (from SpathaArt, the Spatha X outline) and build AppIcon.icns from it.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product spatha-cli 2>&1 | grep -E "error" || true
.build/release/spatha-cli render-icon icon/icon-1024.png
cd icon
rm -rf AppIcon.iconset && mkdir AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s icon-1024.png --out AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s * 2)) $((s * 2)) icon-1024.png --out AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns AppIcon.iconset -o AppIcon.icns
rm -rf AppIcon.iconset
echo "wrote icon/AppIcon.icns"
