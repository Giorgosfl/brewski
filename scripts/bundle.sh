# Builds Brewski and makes the app bundle. Used by scripts/run.sh and scripts/package.sh, doesn't do
# anything by itself. Works from the root of the repo.
#
# BREWSKI_SIGN_IDENTITY says who signs it, as `codesign --sign` wants it. Without it the signature is
# ad hoc, which is only good for this Mac. With it, everything is signed the way Apple wants it for
# notarizing: with the hardened runtime and the time from Apple's server.

# make_bundle <debug or release> <path of the app> [more for swift build]...
make_bundle() {
    local configuration="$1" app="$2"
    shift 2
    local version minimum
    version="$(<VERSION)"
    minimum="$(swift package dump-package | plutil -extract platforms.0.version raw -)"

    # What the linker writes in a program about how it was built. Swift Package Manager leaves the SDK
    # out, and then the oldest macOS it runs on is taken for it. Newer ones draw the old controls then.
    local build=(
        swift build --configuration "$configuration" "$@"
        -Xlinker -platform_version -Xlinker macos -Xlinker "$minimum" -Xlinker "$(xcrun --show-sdk-version)"
    )
    "${build[@]}" --product Brewski
    "${build[@]}" --product BrewskiAsk
    local products
    products="$("${build[@]}" --show-bin-path)"

    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$products/Brewski" "$products/BrewskiAsk" "$app/Contents/MacOS/"
    cp icon/Brewski.icns "$app/Contents/Resources/"
    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>Brewski</string>
    <key>CFBundleIconFile</key><string>Brewski</string>
    <key>CFBundleIdentifier</key><string>io.github.giorgosfl.brewski</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Brewski</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>$minimum</string>
    <key>NSAppleEventsUsageDescription</key><string>Homebrew asks an open app to quit before it updates or uninstalls it.</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
}

# sign_bundle <path of the app>
# Nothing in the app may change after this. The app only trusts a helper with a valid signature.
sign_bundle() {
    local app="$1" identity="${BREWSKI_SIGN_IDENTITY:--}"
    local all=(--force --sign "$identity") only_app=(--force --sign "$identity")
    if [[ "$identity" != - ]]; then
        all+=(--timestamp)
        # With "runtime", macOS doesn't even ask whether Homebrew may quit an open app without this permission.
        only_app+=(--timestamp --options runtime --entitlements scripts/Brewski.entitlements)
    fi
    # First the helper that passes on the password. "runtime" keeps other programs from getting into it.
    codesign "${all[@]}" --options runtime \
        --identifier io.github.giorgosfl.brewski.ask "$app/Contents/MacOS/BrewskiAsk"
    codesign "${only_app[@]}" "$app"
}
