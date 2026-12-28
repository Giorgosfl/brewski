#!/bin/bash
# Draws the app icon again and writes icon/Brewski.icns, which goes in the app. Only needed after
# changing icon/draw-icon.swift.
#   scripts/make-icon.sh
set -euo pipefail
cd "$(dirname "$0")/.."

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pictures="$work/Brewski.iconset"

swift icon/draw-icon.swift "$pictures"

# macOS 27 puts every 16 and 32 pixel picture for ordinary displays on a grey plate, whatever its
# shape. Without them it scales down the one of 128, without a plate. Retina displays use the @2x
# versions, which are fine.
rm "$pictures/icon_16x16.png" "$pictures/icon_32x32.png"

iconutil --convert icns --output icon/Brewski.icns "$pictures"
echo "Made icon/Brewski.icns"
