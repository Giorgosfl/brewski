import Foundation
import Testing

@testable import BrewskiCore

/// What is made of Homebrew's answers. The answers come from `scripts/fake-brew`.
@Suite(.timeLimit(.minutes(1))) struct InstalledReaderTests {
    private func read(_ files: [String: String]) async throws -> InstalledContents {
        let homebrew = try FakeHomebrew(files)
        return try await InstalledReader(runner: homebrew.runner).read()
    }

    private func readEverything() async throws -> InstalledContents {
        try await read(["installed.json": InstalledFixtures.everything])
    }

    private func tool(_ token: String) -> CatalogItem.ID { .init(kind: .commandLineTool, token: token) }
    private func app(_ token: String) -> CatalogItem.ID { .init(kind: .app, token: token) }

    // MARK: Entries

    @Test func aBadEntryDoesNotStopTheOthers() async throws {
        let contents = try await readEverything()
        #expect(contents.items.map(\.id) == [
            app("sample-browser"), tool("someone/tools/sample-bun"), tool("sample-git"), tool("sample-node"),
            app("sample-odd"), tool("sample-odd"), tool("sample-ssl"),
        ])
    }

    @Test func versionIsWhatHomebrewWrites() async throws {
        let contents = try await readEverything()
        #expect(contents.item(tool("sample-node"))?.version == "26.15.1_2")
        #expect(contents.item(tool("sample-node"))?.item.version == "26.15.1")
        #expect(contents.item(app("sample-browser"))?.version == "1.101.68.0,201.68")
        #expect(contents.item(app("sample-browser"))?.item.version == "1.102.0,201.9")
        #expect(contents.item(tool("sample-ssl"))?.version == "4.1.1")
    }

    @Test func severalVersionsAtOnce() async throws {
        let git = try #require(try await readEverything().item(tool("sample-git")))
        #expect(git.versions == ["2.97.0", "2.98.0"])
        // The one in use, not the newest.
        #expect(git.version == "2.97.0")
        #expect(!git.isExtra)
    }

    @Test func oddEntriesAreKeptWithWhatIsKnown() async throws {
        let contents = try await readEverything()
        for id in [tool("sample-odd"), app("sample-odd")] {
            let odd = try #require(contents.item(id))
            #expect(odd.version == nil)
            #expect(odd.versions.isEmpty)
            #expect(!odd.isHeld)
            // Never hidden because of something that is unclear.
            #expect(!odd.isExtra)
        }
    }

    @Test func separatesChosenFromExtras() async throws {
        let contents = try await readEverything()
        #expect(contents.extras.map(\.token) == ["sample-ssl"])
        #expect(contents.chosen.count == contents.items.count - 1)
        #expect(!contents.chosen.contains { $0.token == "sample-ssl" })
    }

    @Test func heldItems() async throws {
        let contents = try await readEverything()
        #expect(contents.items.filter(\.isHeld).map(\.item.token) == ["sample-browser", "sample-node"])
    }

    @Test func appsThatUpdateThemselves() async throws {
        let contents = try await readEverything()
        #expect(contents.items.filter(\.updatesItself).map(\.item.token) == ["sample-browser"])
    }

    @Test func unofficialItemsKeepTheirSourceAndDetails() async throws {
        let contents = try await readEverything()
        let bun = try #require(contents.item(tool("someone/tools/sample-bun")))
        #expect(bun.item.displayName == "sample-bun")
        #expect(bun.item.summary == "Bakes samples")
        #expect(bun.item.homepage == URL(string: "https://example.com/bun"))
        // Something in the catalog with the same short name is another item.
        #expect(contents.item(tool("sample-bun")) == nil)
    }

    @Test func noticesAndNotesComeAlong() async throws {
        let homebrew = try FakeHomebrew(["installed.json": InstalledFixtures.everything])
        let contents = try await InstalledReader(runner: homebrew.runner).read()
        let notice = try #require(contents.item(tool("sample-ssl"))?.item.deprecation)
        #expect(notice.reason == "unmaintained")
        #expect(notice.replacement == tool("sample-tls"))
        #expect(contents.item(tool("sample-node"))?.item.caveats == "Look in \(homebrew.folder.path)/etc.")
    }

    // MARK: Finding

    @Test func findsByAnyNameHomebrewUses() async throws {
        let contents = try await readEverything()
        let bun = tool("someone/tools/sample-bun")
        #expect(contents.item(named: "sample-bun", kind: .commandLineTool)?.id == bun)
        #expect(contents.item(named: "someone/tools/sample-bun", kind: .commandLineTool)?.id == bun)
        #expect(contents.item(named: "sample-web", kind: .app)?.id == app("sample-browser"))
        #expect(contents.item(named: "sample-io", kind: .commandLineTool)?.id == tool("sample-node"))
        #expect(contents.item(named: "sample-browser", kind: .commandLineTool) == nil)
        #expect(contents.item(named: "Sample Browser", kind: .app) == nil)
    }

    @Test func aCurrentNameWinsFromAnOldOne() {
        let renamed = InstalledItem(
            item: CatalogItem(kind: .app, token: "a-new", displayName: "A"), oldNames: ["b"])
        let other = InstalledItem(item: CatalogItem(kind: .app, token: "b", displayName: "B"))
        #expect(InstalledContents([renamed, other]).item(named: "b", kind: .app) == other)
    }

    // MARK: What only `brew list` knows

    @Test func addsWhatInfoLeavesOut() async throws {
        let contents = try await read([
            "installed.json": InstalledFixtures.everything,
            // Includes a source left out, and names from before something was renamed.
            "formulae.txt": "sample-bun 1.5.0\nsample-io 26.15.1_2\nsample-lost 1.0 1.1_1\nsample-gone 3.0\n",
            "casks.txt": "sample-browser\nsample-web\nsample-lost\n",
        ])
        #expect(contents.items.count == 10)
        #expect(contents.item(tool("sample-lost"))?.versions == ["1.0", "1.1_1"])
        #expect(contents.item(tool("sample-lost"))?.version == nil)
        #expect(contents.item(tool("sample-gone"))?.version == "3.0")
        #expect(contents.item(app("sample-lost"))?.versions == [])
        #expect(contents.item(app("sample-lost"))?.isExtra == false)
    }

    // MARK: Nothing, or no answer

    @Test func nothingInstalled() async throws {
        #expect(try await read(["installed.json": InstalledFixtures.answer()]).isEmpty)
    }

    @Test(arguments: ["", "[]", "{}", #"{"formulae": []}"#, #"{"formulae": [], "casks": []"#, "Error"])
    func anAnswerThatCannotBeReadIsAProblem(answer: String) async throws {
        let problem = await #expect(throws: Trouble.self) { try await read(["installed.json": answer]) }
        #expect(problem?.report.message == "Homebrew's answer about what is installed makes no sense to Brewski.")
        #expect(problem?.report.advice != nil)
        #expect(problem?.words.commands == ["brew info --installed --json=v2"])
    }

    @Test func aFailedCommandIsAProblem() async throws {
        let problem = await #expect(throws: Trouble.self) { try await read([:]) }
        #expect(problem?.report.message == "Homebrew says: “nothing to read”.")
        #expect(problem?.words.lines == ["Error: nothing to read"])
        let missing = InstalledReader(runner: BrewRunner(executable: URL(filePath: "/nowhere/brew")))
        let other = await #expect(throws: Trouble.self) { try await missing.read() }
        #expect(other?.report.message == "Homebrew couldn't be started: No such file or directory.")
    }
}

@Suite struct InstalledVersionTests {
    private func installed(_ version: String?) -> InstalledItem {
        InstalledItem(item: CatalogItem(kind: .app, token: "sample", displayName: "Sample"), version: version)
    }

    @Test(arguments: [
        ("26.15.1_2", "26.15.1_2"), ("1.101.68.0,201.68", "1.101.68.0"), ("latest", nil), (nil, nil),
    ] as [(String?, String?)])
    func friendly(version: String?, expected: String?) {
        #expect(installed(version).friendlyVersion == expected)
    }

    @Test func looksPastTheRevision() {
        #expect(installed("26.15.1_2").looksLike(version: "26.15.1"))
        #expect(installed("26.15.1").looksLike(version: "26.15.1"))
        #expect(!installed("26.15.1_2").looksLike(version: "26.15"))
        #expect(!installed("1.0_beta").looksLike(version: "1.0"))
        #expect(!installed(nil).looksLike(version: "1.0"))
        #expect(!installed("1.0").looksLike(version: nil))
    }
}
