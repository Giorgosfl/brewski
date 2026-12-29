#!/bin/bash
# Makes the finished app, for Apple silicon only: dist/release/Brewski.app and a zip of it with the
# version in its name. Doesn't open it, and doesn't touch the copy that scripts/run.sh makes.
#   scripts/package.sh
# The version comes from the file VERSION.
#
# Without anything else macOS stops the app on another Mac, until someone allows it in System Settings.
# For an app that opens everywhere, set both of these:
#   BREWSKI_SIGN_IDENTITY   the certificate, "Developer ID Application: <name> (<team>)". What there is:
#                             security find-identity -v -p codesigning
#   BREWSKI_NOTARY_PROFILE  the name under which the login for Apple's check is in the keychain. Once,
#                           by hand, because it asks for a password:
#                             xcrun notarytool store-credentials <name>
# Only these two names are ever used here, never a password or a key. With only the first one, the app is
# signed but not checked by Apple.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/bundle.sh

if [[ $# -gt 0 ]]; then echo "usage: scripts/package.sh" >&2; exit 2; fi

folder="$PWD/dist/release"
app="$folder/Brewski.app"
zip="$folder/Brewski-$(<VERSION).zip"
new="$folder/new/Brewski.app"

identity="${BREWSKI_SIGN_IDENTITY:--}"
profile="${BREWSKI_NOTARY_PROFILE:-}"

stop() {
    printf '%s\n' "$@" >&2
    exit 1
}

# Before building, because that takes a while.
if [[ "$identity" == - && -n "$profile" ]]; then
    stop "BREWSKI_NOTARY_PROFILE is set, but BREWSKI_SIGN_IDENTITY isn't." \
        "Apple only checks an app that is signed with a Developer ID Application certificate."
fi
if [[ "$identity" != - ]]; then
    certificates="$(security find-identity -v -p codesigning)"
    if ! grep -qF -- "$identity" <<<"$certificates"; then
        stop "There is no certificate “$identity” on this Mac." \
            "It takes a Developer ID Application certificate from a paid Apple Developer account, with its" \
            "private key in the keychain. Without BREWSKI_SIGN_IDENTITY you get an app for this Mac only."
    fi
    if [[ -n "$profile" ]] && ! grep -F -- "$identity" <<<"$certificates" | grep -q "Developer ID Application"; then
        stop "“$identity” isn't a Developer ID Application certificate, and Apple only checks apps signed with one."
    fi
fi

# Sends the app to Apple, waits for the answer and puts the proof in the app, so it also opens offline.
notarize() {
    local app="$1" upload="$folder/new/upload.zip" answer status id
    ditto -c -k --norsrc --noextattr --keepParent "$app" "$upload"
    echo "Sending it to Apple. The answer usually takes a few minutes."
    if ! answer="$(xcrun notarytool submit "$upload" --keychain-profile "$profile" --wait --timeout 1h --output-format plist)"; then
        rm -f "$upload"
        stop "Apple's check couldn't be done, see above. The login has to be in the keychain as “$profile”:" \
            "  xcrun notarytool store-credentials"
    fi
    rm -f "$upload"
    status="$(plutil -extract status raw - <<<"$answer")" || status=unknown
    id="$(plutil -extract id raw - <<<"$answer")" || id=""
    if [[ "$status" != Accepted ]]; then
        # It ends well as soon as there is an answer, also when that is a no. The reasons are in the log.
        if [[ -n "$id" ]]; then xcrun notarytool log "$id" --keychain-profile "$profile" >&2 || true; fi
        stop "Apple didn't accept the app: $status. The reasons are above."
    fi
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose "$app"
}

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
# Before the zip is made, because this adds something to the app.
if [[ -n "$profile" ]]; then notarize "$new"; fi

stop_if_open
rm -rf "$app" "$folder"/Brewski-*.zip
mv "$new" "$app"
rmdir "${new%/*}"
# Without what macOS notes next to files. `unzip` would make files of that, which breaks the signature.
ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"

echo "Made $app"
echo "Made $zip"
if [[ "$identity" == - ]]; then
    echo "Not signed with a certificate: a downloaded copy has to be allowed in System Settings first."
elif [[ -z "$profile" ]]; then
    echo "Signed, but not checked by Apple. For that, set BREWSKI_NOTARY_PROFILE too."
fi
