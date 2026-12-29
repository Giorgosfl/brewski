#!/bin/bash
# Gets a version ready to publish, and says what publishing would do. Publishes nothing by itself.
#   scripts/release.sh              checks everything, makes the zip and prints what would happen
#   scripts/release.sh --publish    the same, and then really makes the release on GitHub
#   --prerelease                    with either: a version for testing
#
# It stops if this isn't a clean `main`, if the version in VERSION was released before, or if a test
# fails. Publishing also needs `gh` signed in to GitHub. Without the certificate and the login for Apple's
# check, see scripts/package.sh, macOS warns people about the app and they have to allow it themselves.
#
# Every Brewski that is out there offers what is published here, except with --prerelease. It looks for
# `v<version>` and `Brewski-<version>.zip`, so those names can't change.
#
# Never replace the zip of a release that is out: Homebrew would refuse it for everyone, because its
# SHA-256 isn't the one it knows. Raise the number in VERSION and publish a new one.
set -euo pipefail
cd "$(dirname "$0")/.."

publish=false
prerelease=false
for option in "$@"; do
    case "$option" in
        --publish) publish=true ;;
        --prerelease) prerelease=true ;;
        *) echo "usage: scripts/release.sh [--publish] [--prerelease]" >&2; exit 2 ;;
    esac
done

stop() {
    printf '%s\n' "$@" >&2
    exit 1
}

# What only matters for publishing. Without --publish it is said at the end.
missing=()
needed_to_publish() {
    if $publish; then stop "$1"; fi
    missing+=("$1")
}

version="$(<VERSION)"
tag="v$version"
zip="dist/release/Brewski-$version.zip"
commit="$(git rev-parse HEAD)"

[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || stop "The version in VERSION has to look like 1.2.3, not “$version”."
branch="$(git branch --show-current)"
[[ "$branch" == main ]] || stop "Releases are made from main, and this is “${branch:-no branch}”."
[[ -z "$(git status --porcelain)" ]] || stop "There are changes that aren't committed:" "$(git status --short)"
[[ -z "$(git tag --list "$tag")" ]] || stop "There is a $tag already. Raise the number in VERSION."
# Only looks, changes nothing here or there.
if there="$(git ls-remote origin refs/heads/main "refs/tags/$tag")"; then
    if grep -q "refs/tags/$tag$" <<<"$there"; then stop "There is a $tag on GitHub already. Raise the number in VERSION."; fi
    grep -q "^$commit.refs/heads/main$" <<<"$there" || needed_to_publish "This main isn't the same as the one on GitHub. Push or pull first."
else
    stop "Couldn't ask GitHub whether there is a $tag already."
fi

notes=""
if [[ -z "${BREWSKI_SIGN_IDENTITY:-}" || -z "${BREWSKI_NOTARY_PROFILE:-}" ]]; then
    notes="Apple hasn't checked this app, so macOS stops it the first time. The README says how to open it. "
fi
if visibility="$(gh repo view --json visibility --jq .visibility)"; then
    [[ "$visibility" == PUBLIC ]] || needed_to_publish "The repo is private, so nobody else could download it."
else
    needed_to_publish "gh can't get to the repo on GitHub, see above."
fi
ls LICENSE* >/dev/null 2>&1 || needed_to_publish "There is no LICENSE yet."

echo "Running the tests…"
swift build --build-tests
swift test --skip-build || stop "The tests don't pass, so there is no release."

scripts/package.sh
inside="$(plutil -extract CFBundleShortVersionString raw dist/release/Brewski.app/Contents/Info.plist)"
[[ "$inside" == "$version" ]] || stop "The app says it is version $inside, but VERSION says $version."
[[ -z "$(git status --porcelain)" && "$(git rev-parse HEAD)" == "$commit" ]] || stop "Something in the repo changed in the meantime. Start again."
sum="$(shasum -a 256 "$zip" | cut -d ' ' -f 1)"

release=(gh release create "$tag" "$zip" --target "$commit" --title "Brewski $version"
    --generate-notes --notes "${notes}For Macs with Apple silicon and macOS 15 or later. SHA-256 of the zip: $sum")
if $prerelease; then release+=(--prerelease); fi

echo
echo "Version  $version"
echo "Commit   $commit"
echo "File     $zip"
echo "SHA-256  $sum"
echo
if $publish; then
    "${release[@]}"
    echo "Published. For the cask: version \"$version\", sha256 \"$sum\""
    exit
fi
echo "Nothing is published. With --publish this would run:"
printf ' %q' "${release[@]}"
echo
if [[ ${#missing[@]} -gt 0 ]]; then
    echo
    echo "That can't be done yet:"
    printf '  - %s\n' "${missing[@]}"
fi
