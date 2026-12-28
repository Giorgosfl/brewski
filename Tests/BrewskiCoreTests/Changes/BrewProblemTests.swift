import Testing

@testable import BrewskiCore

@Suite struct BrewProblemTests {
    /// In the words of Homebrew, `sudo` and `curl`.
    static let lines: [(String, BrewProblem)] = [
        ("sudo: a terminal is required to read the password; either use ssh's -t option", .needsPassword),
        ("sudo: a password is required", .needsPassword),
        ("Error: sample: The pkg artifact requires sudo, but sudo is unavailable or HOMEBREW_NO_SUDO is set.", .needsPassword),
        (
            "Error: sample-zip: It seems there is already an App at '/Applications/Sample's Zip.app'.",
            .alreadyThere(path: "/Applications/Sample's Zip.app")
        ),
        ("It seems there is already a Binary at '/opt/homebrew/bin/zip'.", .alreadyThere(path: "/opt/homebrew/bin/zip")),
        ("Error: Refusing to load formula a/b/c from untrusted tap a/b.", .unofficialSource(UnofficialItem(.commandLineTool, "a/b/c"))),
        ("This command requires the tap a/b.", .unofficialSource(nil)),
        ("Error: sample (1.0) reports different checksum: 0a1b", .downloadChanged),
        ("curl: (6) Could not resolve host: example.com", .noConnection),
        ("curl: (7) Failed to connect to example.com port 443", .noConnection),
        ("curl: (28) Operation timed out", .noConnection),
        ("curl: (22) The requested URL returned error: 404", .downloadGone),
        ("Error: Download failed for sample.", .downloadFailed),
        ("Warning: Cask 'x' is unavailable: No Cask with this name exists.", .notFound),
        ("because it is required by node, which is currently installed.", .neededBy(["node"])),
        ("because they are required by a, b@2 and c, which are currently installed.", .neededBy(["a", "b@2", "c"])),
        ("because it is required to build x, which is currently installed.", .neededBy(["x"])),
        ("Error: someone/tools/x is pinned. You must unpin it to uninstall.", .held),
        ("Error: Not upgrading 1 pinned package:", .held),
        (
            "Error: You must `brew unpin a b@2` as installing x requires the latest version of pinned dependencies.",
            .needsHeld(["a", "b@2"])
        ),
        ("These casks can't be upgraded because they require manual installation: x", .manualInstaller),
        ("Error: x: It seems the App source '/Applications/X.app' is not there.", .appMissing(path: "/Applications/X.app")),
        ("Error: A `brew upgrade` process has already locked /opt/homebrew/Cellar/x.", .homebrewBusy),
        ("Error: Another `brew update` process is already running.", .homebrewBusy),
        ("fatal: unable to access 'https://example.com/x/': Could not resolve host: example.com", .noConnection),
        ("Error: No such keg: /opt/homebrew/Cellar/x", .notInstalled),
        ("Error: Cask 'x' is not installed.", .notInstalled),
        (
            "Error: Cannot remove '/Applications/X.app' because your terminal does not have App Management permissions.",
            .needsAppManagement
        ),
        ("Error: Unable to remove some files. Please enable Full Disk Access for your terminal under x.", .needsDiskAccess),
        ("Error: Could not remove these old kegs. Make sure you can write to:", .notAllowed),
        ("Error: Permission denied @ apply2files - /opt/homebrew/Cellar/sample/1.0/file", .notAllowed),
    ]

    @Test(arguments: lines)
    func knowsWhatItIs(line: String, problem: BrewProblem) {
        #expect(BrewProblem(in: output("==> Fetching", line, "Warning: something")) == problem)
    }

    @Test func theMostTellingLineWins() {
        #expect(BrewProblem(in: output("Error: Download failed: x", "curl: (6) Could not resolve host")) == .noConnection)
    }

    @Test func otherProblemsAreNotGuessed() {
        #expect(BrewProblem(in: output("==> Pouring", "Error: something nobody has seen before")) == nil)
        #expect(BrewProblem(in: output("Running installer with `sudo` (which may request your password)...")) == nil)
        #expect(BrewProblem(in: BrewOutput()) == nil)
    }

    @Test func findsTheMainError() {
        #expect(output("==> A", "Error: first", "more", "Error: second").mainError == "first")
        #expect(output("==> A", "it stopped", "  ").mainError == "it stopped")
        #expect(BrewOutput().mainError == nil)
    }
}

func output(_ lines: String...) -> BrewOutput {
    var output = BrewOutput()
    output.lines = lines
    return output
}
