#!/bin/bash
# Builds Brewski, wraps it in an app bundle under dist/ and opens it.
#   scripts/run.sh           optimised build, the way it should feel to use
#   scripts/run.sh --debug   quicker to rebuild
set -euo pipefail
cd "$(dirname "$0")/.."

configuration=release
case "${1:-}" in
    "") ;;
    --debug) configuration=debug ;;
    *) echo "usage: scripts/run.sh [--debug]" >&2; exit 2 ;;
esac

swift build --configuration "$configuration" --product Brewski
swift build --configuration "$configuration" --product BrewskiAsk
products="$(swift build --configuration "$configuration" --show-bin-path)"

app="$PWD/dist/Brewski.app"
executable="$app/Contents/MacOS/Brewski"

# Quit the copy opened from this folder, if any. Copies from other folders are left alone.
pkill -f "^$executable" || true

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$products/Brewski" "$executable"
cp "$products/BrewskiAsk" "$app/Contents/MacOS/BrewskiAsk"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>Brewski</string>
    <key>CFBundleIdentifier</key><string>io.github.giorgosfl.brewski</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Brewski</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSAppleEventsUsageDescription</key><string>Homebrew asks an open app to quit before it updates or uninstalls it.</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
# First the helper that passes on the password. "runtime" keeps other programs from getting into it.
codesign --force --sign - --options runtime --identifier io.github.giorgosfl.brewski.ask "$app/Contents/MacOS/BrewskiAsk"
codesign --force --sign - "$app"

# -n: open this copy even if another folder's Brewski is running.
settings=()
for name in BREWSKI_BREW_PATHS BREWSKI_FAKE_BREW BREWSKI_STANDARD_ACCOUNT BREWSKI_QUIET_AFTER; do
    if [[ -n "${!name:-}" ]]; then settings+=(--env "$name=${!name}"); fi
done
open -n ${settings[@]+"${settings[@]}"} "$app"
echo "Opened $app"
