import Foundation

@testable import BrewskiCore

/// Invented entries in the shape of `brew info --installed --json=v2`.
enum InstalledFixtures {
    static func answer(formulae: [String] = [], casks: [String] = []) -> String {
        """
        {"formulae": [\(formulae.joined(separator: ","))], "casks": [\(casks.joined(separator: ","))]}
        """
    }

    static let everything = answer(
        formulae: [chosenTool, extraTool, unofficialTool, twoVersions, "7", #"{"desc": "No name"}"#, oddTool],
        casks: [app, oddApp, #"{"token": ""}"#]
    )

    /// Has a revision, which is only part of the installed version.
    static let chosenTool = """
        {
          "name": "sample-node", "full_name": "sample-node", "tap": "homebrew/core", "oldnames": ["sample-io"],
          "desc": "Runs samples", "homepage": "https://example.com/node",
          "versions": {"stable": "26.15.1", "head": "HEAD", "bottle": true}, "revision": 2,
          "dependencies": ["sample-ssl"], "caveats": "Look in $HOMEBREW_PREFIX/etc.",
          "installed": [{
            "sbom": null, "version": "26.15.1_2", "used_options": [], "built_as_bottle": true,
            "poured_from_bottle": true, "time": 1798000000, "runtime_dependencies": [],
            "installed_on_request": true
          }],
          "linked_keg": "26.15.1_2", "pinned": true, "outdated": false, "deprecated": false, "disabled": false
        }
        """

    /// Not linked, as for tools that macOS also has.
    static let extraTool = """
        {
          "name": "sample-ssl", "full_name": "sample-ssl", "desc": "Keeps samples secret",
          "versions": {"stable": "4.1.1"}, "installed": [{"version": "4.1.1", "installed_on_request": false}],
          "linked_keg": null, "pinned": false,
          "deprecated": true, "deprecation_date": "2026-11-01", "deprecation_reason": "unmaintained",
          "deprecation_replacement_formula": "sample-tls", "deprecation_replacement_cask": null, "disabled": false
        }
        """

    static let unofficialTool = """
        {
          "name": "sample-bun", "full_name": "someone/tools/sample-bun", "tap": "someone/tools",
          "desc": "Bakes samples", "homepage": "https://example.com/bun", "versions": {"stable": "1.5.0"},
          "installed": [{"version": "1.5.0", "installed_on_request": true}], "linked_keg": "1.5.0", "pinned": false
        }
        """

    /// The older one is in use, and only that one was asked for.
    static let twoVersions = """
        {
          "name": "sample-git", "full_name": "sample-git", "versions": {"stable": "2.98.0"},
          "installed": [
            {"version": "2.97.0", "installed_on_request": true},
            {"version": "2.98.0", "installed_on_request": false}
          ],
          "linked_keg": "2.97.0"
        }
        """

    /// Everything but the name is missing or of the wrong type.
    static let oddTool = """
        {"name": "sample-odd", "full_name": null, "versions": 3, "installed": [5, {"version": null}],
         "linked_keg": 8, "pinned": "yes", "oldnames": "old"}
        """

    static let app = """
        {
          "token": "sample-browser", "full_token": "sample-browser", "old_tokens": ["sample-web"],
          "tap": "homebrew/cask", "name": ["Sample Browser", "Browser"], "desc": "Shows samples",
          "homepage": "https://example.com/browser", "version": "1.102.0,201.9", "installed": "1.101.68.0,201.68",
          "installed_time": 1798000000, "pinned": true, "pinned_version": "1.101.68.0,201.68", "outdated": true,
          "auto_updates": true, "depends_on": {}, "deprecated": false, "disabled": false
        }
        """

    static let oddApp = """
        {"token": "sample-odd", "name": null, "installed": ["1.0"], "pinned": null}
        """
}

/// A folder in which `scripts/fake-brew` pretends to be a Homebrew with things installed.
final class FakeHomebrew: Sendable {
    let folder: URL
    let runner: BrewRunner

    init(_ files: [String: String]) throws {
        folder = FakeBrew.temporaryFile()
        try FileManager.default.createDirectory(at: folder.appending(path: "bin"), withIntermediateDirectories: true)
        let brew = folder.appending(path: "bin/brew")
        try FileManager.default.createSymbolicLink(at: brew, withDestinationURL: FakeBrew.executable)
        runner = BrewRunner(executable: brew)
        for (name, text) in files { try write(text, to: name) }
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    func write(_ text: String, to name: String) throws {
        // In one go, so `brew` never sees half of it.
        try Data(text.utf8).write(to: folder.appending(path: "bin/\(name)"), options: .atomic)
    }

    func remove(_ name: String) throws {
        try FileManager.default.removeItem(at: folder.appending(path: "bin/\(name)"))
    }

    /// How often it was asked what is installed. Needs an empty `reads` file.
    var readCount: Int {
        get throws {
            try String(contentsOf: folder.appending(path: "bin/reads"), encoding: .utf8).count { $0 == "\n" }
        }
    }
}
