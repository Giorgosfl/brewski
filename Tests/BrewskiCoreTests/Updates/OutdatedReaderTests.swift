import Foundation
import Testing

@testable import BrewskiCore

/// Reading the answer of `brew outdated --json=v2`.
struct OutdatedReaderTests {
    private func entries(_ text: String) throws -> [OutdatedEntry] {
        try OutdatedReader.entries(from: Data(text.utf8))
    }

    @Test func readsToolsAndApps() throws {
        #expect(try entries("""
            {"formulae": [
              {"name": "sample-node", "installed_versions": ["26.15.1_2"], "current_version": "26.15.1_3",
               "pinned": false, "pinned_version": null},
              {"name": "someone/tools/sample-bun", "installed_versions": ["1.4", "1.5"], "current_version": "1.6",
               "pinned": true, "pinned_version": "1.5"}],
             "casks": [
              {"name": "sample-zip", "installed_versions": ["1.0,10"], "current_version": "1.1,11",
               "pinned": false, "pinned_version": null}]}
            """) == [
                OutdatedEntry(kind: .commandLineTool, name: "sample-node", installedVersions: ["26.15.1_2"],
                              newVersion: "26.15.1_3", isHeld: false),
                OutdatedEntry(kind: .commandLineTool, name: "someone/tools/sample-bun", installedVersions: ["1.4", "1.5"],
                              newVersion: "1.6", isHeld: true),
                OutdatedEntry(kind: .app, name: "sample-zip", installedVersions: ["1.0,10"], newVersion: "1.1,11",
                              isHeld: false),
            ])
        #expect(try entries(#"{"formulae": [], "casks": []}"#).isEmpty)
    }

    /// Never a part of the answer: what is left out would look up to date.
    @Test(arguments: [
        "",
        "nonsense",
        "{}",
        #"{"formulae": []}"#,
        #"{"formulae": [], "casks": [{"name": "sample-zip"}]}"#,
        #"{"formulae": [7], "casks": []}"#,
        #"{"formulae": [], "casks": [{"name": "", "installed_versions": [], "current_version": "1", "pinned": false}]}"#,
    ])
    func anythingElseFails(text: String) {
        #expect(throws: (any Error).self) { try entries(text) }
    }

    /// A difference that is only in the revision has to stay visible.
    @Test(arguments: [
        ("5.5.0", "5.6.0", "5.5.0 → 5.6.0"),
        ("26.15.1_2", "26.15.1_3", "26.15.1_2 → 26.15.1_3"),
        ("1.0,10", "1.1,11", "1.0 → 1.1"),
        ("1.0,10", "1.0,11", "1.0,10 → 1.0,11"),
        (nil, "2.0,5", "2.0"),
    ] as [(String?, String, String)])
    func versionsSideBySide(old: String?, new: String, text: String) {
        #expect(VersionChange(from: old, to: new).text == text)
    }
}
