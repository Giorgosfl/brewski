#!/bin/bash
# Makes the finished app, for Apple silicon only: dist/release/Brewski.app and a zip of it with the
# version in its name. Doesn't open it, and doesn't touch the copy that scripts/run.sh makes.
#   scripts/package.sh
# The version comes from the file VERSION. Signed for this Mac only, unless BREWSKI_SIGN_IDENTITY is
# set, see scripts/bundle.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/bundle.sh

if [[ $# -gt 0 ]]; then echo "usage: scripts/package.sh" >&2; exit 2; fi

folder="$PWD/dist/release"
app="$folder/Brewski.app"
zip="$folder/Brewski-$(<VERSION).zip"
new="$folder/new/Brewski.app"

stop_if_open() {
    if pgrep -qf "^$app/Contents/MacOS/Brewski"; then
        echo "$app is open. Quit it first." >&2
        exit 1
    fi
}

stop_if_open
make_bundle release "$new" --arch arm64
# What is only there for debugging also has the folders of this Mac in it.
strip -Sx "$new/Contents/MacOS/Brewski" "$new/Contents/MacOS/BrewskiAsk"
for program in Brewski BrewskiAsk; do
    if [[ "$(lipo -archs "$new/Contents/MacOS/$program")" != arm64 ]]; then
        echo "$program isn't built for arm64 only." >&2
        exit 1
    fi
done
sign_bundle "$new"
codesign --verify --deep --strict "$new"

stop_if_open
rm -rf "$app" "$folder"/Brewski-*.zip
mv "$new" "$app"
rmdir "${new%/*}"
# Without what macOS notes next to files. `unzip` would make files of that, which breaks the signature.
ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"

echo "Made $app"
echo "Made $zip"
