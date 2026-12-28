import Testing

@testable import BrewskiCore

/// The texts have the form of real answers from Homebrew 7.0.22.
@Suite struct DryRunTests {
    private func read(_ text: String, about kind: CatalogItem.Kind = .commandLineTool) -> DryRun? {
        DryRun(text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init), about: kind)
    }

    @Test func aToolByItself() throws {
        let dryRun = try #require(read("""
            ==> Would install 1 formula:
            sample-tree 2.3.2 (66.6KB)
            ==> Downloading https://example.com/v2/sample-tree/manifests/sha256:0a1b
            Already downloaded: /Users/someone/Library/Caches/Homebrew/downloads/0a1b--sample-tree.json

            """))
        #expect(dryRun.parts(.install, .requested) == [.init(name: "sample-tree", version: "2.3.2", size: "66.6KB")])
        #expect(dryRun.sections.count == 1)
        #expect(!dryRun.isEmpty)
    }

    /// With several, Homebrew lines the versions up.
    @Test func aToolWithExtras() throws {
        let dryRun = try #require(read("""
            ==> Would install 1 formula:
            sample-get 1.25.0_2 (18MB)
            ==> Would install 3 dependencies for sample-get:
            libsample    2.3.8
            sample@3.15  3.15.3
            sample++     r3222
            """))
        #expect(dryRun.parts(.install, .dependencies) == [
            .init(name: "libsample", version: "2.3.8"),
            .init(name: "sample@3.15", version: "3.15.3"),
            .init(name: "sample++", version: "r3222"),
        ])
    }

    @Test func anAppByItself() throws {
        let dryRun = try #require(read("==> Would install 1 cask:\nsample-zip\n", about: .app))
        #expect(dryRun.parts(.install, .requested) == [.init(name: "sample-zip")])
    }

    /// Apps and tools are on one line there, without versions.
    @Test(arguments: [["sample-token"], ["sample-hub", "unity"], ["a", "b@2", "c++", "x264", "e", "f", "g"]])
    func anAppWithExtras(names: [String]) throws {
        let word = names.count == 1 ? "dependency" : "dependencies"
        let dryRun = try #require(read("""
            ==> Would install 1 cask:
            sample-studio
            ==> Would install \(names.count) \(word) for sample-studio:
            \(names.joined(separator: " "))
            """, about: .app))
        #expect(dryRun.parts(.install, .dependencies).map(\.name) == names)
        #expect(dryRun.parts(.install, .dependencies).allSatisfy { $0.version == nil })
    }

    @Test func updatesOfWhatIsThere() throws {
        let dryRun = try #require(read("""
            ==> Would install 1 formula:
            sample-get 1.25.0
            ==> Would upgrade 1 dependency for sample-get:
            sample-ssl 3.5.9 -> 3.5.10
            ==> Would upgrade 2 dependents of upgraded formula:
            sample-node  26.15.1  -> 26.16.0
            sample-git   2.97.0_1 -> 2.98.0
            """))
        #expect(dryRun.parts(.upgrade, .dependencies) == [
            .init(name: "sample-ssl", version: "3.5.10", oldVersion: "3.5.9")
        ])
        #expect(dryRun.parts(.upgrade, .dependents).map(\.name) == ["sample-node", "sample-git"])
        #expect(dryRun.parts(.upgrade, .dependents).map(\.oldVersion) == ["26.15.1", "2.97.0_1"])
    }

    @Test func whatIsBuiltHere() throws {
        let dryRun = try #require(read("""
            ==> Would install 1 formula:
            sample-get 1.25.0
            ==> 2 homebrew/core formulae that would build from source
            sample-get
            sample-ssl
            """))
        #expect(dryRun.builtFromSource == ["sample-get", "sample-ssl"])
    }

    // MARK: Updating

    @Test func updatesOfTools() throws {
        let dryRun = try #require(read("""
            ==> Would install 1 dependency:
            sample-idn 2.3.8
            ==> Would upgrade 1 dependency:
            sample-ssl 3.5.9 -> 3.5.10
            ==> Would upgrade 2 requested outdated packages
            sample-json 5.5.0 -> 5.6.0 (2.4MB)
            sample-head HEAD-1a2b3c -> latest HEAD
            ==> Would upgrade 1 dependent
            sample-node 26.15.1_2 -> 26.15.1_3 (21.3MB)
            ==> 1 Pinned formula
            sample-held 1.0 -> 2.0
            ==> 2 Deprecated or disabled packages
            sample-json (deprecated)
            sample-old (disabled)
            ==> Would `brew cleanup`
            Would remove: /opt/homebrew/Cellar/sample-json/5.5.0 (12 files, 1.6MB)
            """))
        #expect(dryRun.parts(.upgrade, .requested) == [
            .init(name: "sample-json", version: "5.6.0", oldVersion: "5.5.0", size: "2.4MB"),
            .init(name: "sample-head", version: "latest HEAD", oldVersion: "HEAD-1a2b3c"),
        ])
        // A difference in the revision only is a real update.
        #expect(dryRun.parts(.upgrade, .dependents) == [
            .init(name: "sample-node", version: "26.15.1_3", oldVersion: "26.15.1_2", size: "21.3MB")
        ])
        #expect(dryRun.parts(.install, .dependencies).map(\.name) == ["sample-idn"])
        #expect(dryRun.parts(.upgrade, .dependencies).map(\.name) == ["sample-ssl"])
        #expect(dryRun.held.map(\.name) == ["sample-held"])
        #expect(dryRun.discontinued == [
            .init(name: "sample-json", isDisabled: false), .init(name: "sample-old", isDisabled: true),
        ])
    }

    @Test func updatesOfApps() throws {
        let dryRun = try #require(read("""
            ==> Would upgrade 1 requested outdated package
            sample-zip 1.0.0 -> 1.0.1
            """, about: .app))
        #expect(dryRun.parts(.upgrade, .requested) == [.init(name: "sample-zip", version: "1.0.1", oldVersion: "1.0.0")])
    }

    @Test(arguments: [
        "==> Would upgrade 2 requested outdated packages\nsample-get 1.0 -> 2.0",
        "==> Would upgrade 1 requested outdated package\nsample-get and more",
        "==> Would upgrade 1 dependent\nsample-get 1.0 -> 2.0\nsample-tree 1.0 -> 2.0",
        "==> Would reinstall 1 dependent\nsample-get 1.0",
        "==> 1 Pinned formula\n",
        "==> 1 Deprecated or disabled package\nsample-get (replaced)",
        "==> Would `brew cleanup`\nRemoving: everything",
    ])
    func unknownAnswersAboutUpdates(text: String) {
        #expect(read(text) == nil)
        #expect(read(text, about: .app) == nil)
    }

    @Test func nothingAtAll() throws {
        #expect(try #require(read("")).isEmpty)
        #expect(try #require(read("\n\n")).isEmpty)
    }

    /// Never a part of an answer: what is missing could be the thing someone should know.
    @Test(arguments: [
        "Would install sample-tree",
        "sample-tree 2.3.2",
        "==> Would install 1 formula:",
        "==> Would install 1 formula:\nsample-tree",
        "==> Would install 2 formulae:\nsample-tree 2.3.2",
        "==> Would install 1 cask:\nsample-zip sample-other",
        "==> Would install 1 cask:\nsample-zip\n==> Would install 3 dependencies for sample-zip:\na b",
        "==> Would install some casks:\nsample-zip",
        "==> Would remove 1 cask:\nsample-zip",
        "==> Would install 1 plugin:\nsample-zip",
        "==> Would install 1 cask:\nsample-zip\n==> Also removes\nsample-other",
        "==> 2 homebrew/core formulae that would build from source\nsample-get",
    ])
    func anythingElseIsNotUnderstood(text: String) {
        #expect(read(text, about: text.contains("cask") ? .app : .commandLineTool) == nil)
    }
}
