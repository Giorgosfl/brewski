#!/bin/bash
# Builds Brewski, wraps it in an app bundle under dist/ and opens it.
#   scripts/run.sh           optimised build, the way it should feel to use
#   scripts/run.sh --debug   quicker to rebuild
# For a finished app to give to someone, see scripts/package.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/bundle.sh

configuration=release
case "${1:-}" in
    "") ;;
    --debug) configuration=debug ;;
    *) echo "usage: scripts/run.sh [--debug]" >&2; exit 2 ;;
esac

app="$PWD/dist/Brewski.app"
new="$PWD/dist/new/Brewski.app"
make_bundle "$configuration" "$new"
sign_bundle "$new"

# Quit the copy opened from this folder, if any. Copies from other folders are left alone.
pkill -f "^$app/Contents/MacOS/Brewski" || true
rm -rf "$app"
mv "$new" "$app"
rmdir "${new%/*}"

# -n: open this copy even if another folder's Brewski is running.
settings=()
for name in BREWSKI_BREW_PATHS BREWSKI_FAKE_BREW BREWSKI_STANDARD_ACCOUNT BREWSKI_QUIET_AFTER BREWSKI_PASTEBOARD; do
    if [[ -n "${!name:-}" ]]; then settings+=(--env "$name=${!name}"); fi
done
open -n ${settings[@]+"${settings[@]}"} "$app"
echo "Opened $app"
