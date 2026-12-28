import Foundation
import Testing

@testable import BrewskiCore

/// These names come out of Homebrew's output and go into commands.
@Suite struct UnofficialItemTests {
    @Test(arguments: ["someone/tools/thing", "a/b/c", "Some-One/my.tools_2/thing@2.1", "a/b/lib++", "1a/2b/3c"])
    func acceptsNormalNames(_ name: String) throws {
        let item = try #require(UnofficialItem(.commandLineTool, name))
        #expect(item.fullName == name)
        #expect(item.id == CatalogItem.ID(kind: .commandLineTool, token: name))
    }

    @Test(arguments: [
        // Would be read as an option, as a whole or in part.
        "--tap/tools/thing", "-a/b/c", "a/-b/c", "a/b/--force", "a/b/-c", "--formula", "-", "--",
        // Not a full name.
        "", "thing", "a/b", "a/b/", "/a/b", "a//b", "a/b/c/d", "//", "a/b/c/",
        // Leads somewhere else.
        "../b/c", "a/../c", "a/b/..", "./b/c", "a/b/.c", "~/b/c", "https://example.com/a/b/c",
        // Means something to a shell.
        "a/b/c;ls", "a/b/$(ls)", "a/b/`ls`", "a/b/c|d", "a/b/c&d", "a/b/c>d", "a/b/*", "a/b/c'", "a/b/c\"", "a/b/{c,d}", "a\\b/c/d",
        // Spaces, and what nobody sees.
        "a/b/c d", " a/b/c", "a/b/c ", "a/b/c\n", "a/b/c\n--force", "a/b/c\t", "a/b/c\0", "a/b/c\u{1B}[31m", "a/b/c\u{200B}", "a/b/c\u{202E}x",
        // Looks like something else.
        "а/b/c", "a/b/ｃ", "a/b/é", "a∕b∕c", "a/b/١",
        // Homebrew's own are never unofficial.
        "homebrew/core/wget", "Homebrew/cask/keka", "homebrew/fake/thing",
    ])
    func refusesEverythingElse(_ name: String) {
        #expect(UnofficialItem(.commandLineTool, name) == nil)
        #expect(UnofficialItem(.app, name) == nil)
        #expect(UnofficialItem(refusal: "Error: Refusing to load formula \(name) from untrusted tap a/b.") == nil)
    }

    @Test func refusesEndlessNames() {
        #expect(UnofficialItem(.app, "a/b/" + String(repeating: "c", count: 200)) != nil)
        #expect(UnofficialItem(.app, "a/b/" + String(repeating: "c", count: 201)) == nil)
        #expect(SourceName(String(repeating: "a", count: 101) + "/b") == nil)
    }

    @Test func readsWhatIsRefused() {
        #expect(UnofficialItem(refusal: "Error: Refusing to load formula a/b.c/d from untrusted tap a/b.c.")
            == UnofficialItem(.commandLineTool, "a/b.c/d"))
        #expect(UnofficialItem(refusal: "Refusing to load cask a/b/c from untrusted tap a/b") == UnofficialItem(.app, "a/b/c"))
        // The item isn't from the source that is mentioned.
        #expect(UnofficialItem(refusal: "Error: Refusing to load cask a/b/c from untrusted tap a/x.") == nil)
        #expect(UnofficialItem(refusal: "Error: Refusing to load command a/b/c from untrusted tap a/b.") == nil)
        #expect(UnofficialItem(refusal: "Error: Refusing to load cask a/b/c from untrusted tap a/b. Then do this.") == nil)
    }

    /// As separate arguments, and never the whole source.
    @Test func approvesOnlyTheItem() throws {
        let tool = try #require(UnofficialItem(.commandLineTool, "a/b/c")), app = try #require(UnofficialItem(.app, "a/b/c"))
        #expect(BrewCommand.approve(tool).arguments == ["trust", "--formula", "a/b/c"])
        #expect(BrewCommand.approve(app).arguments == ["trust", "--cask", "a/b/c"])
        #expect(BrewCommand.withdrawApproval(of: app).arguments == ["untrust", "--cask", "a/b/c"])
        #expect(BrewCommand.withdrawApproval(of: tool.source).arguments == ["untrust", "--tap", "a/b"])
        #expect(BrewCommand.approvals.arguments == ["trust", "--json=v1"])
    }
}

@Suite struct SourceDetailsTests {
    private func details(_ remote: String) async throws -> SourceDetails? {
        let homebrew = try FakeHomebrew(["sources.txt": "a/b \(remote)"])
        let name = try #require(SourceName("a/b"))
        return await SourceDetails.read([name], using: homebrew.runner)?.first
    }

    @Test func readsTheRealAddress() async throws {
        let source = try #require(try await details("https://github.com/A/homebrew-b"))
        #expect(source.address == "https://github.com/A/homebrew-b")
        #expect(source.isHere)
        #expect(!source.isApprovedAsWhole)
        #expect(source.isAtUsualAddress)
        #expect(source.owner == "A on GitHub")
        #expect(source.warning == nil)
    }

    /// Anyone can give a source at another address a name that looks good.
    @Test(arguments: [
        ("https://github.com/evil/homebrew-b", "evil on GitHub"), ("https://example.com/a/homebrew-b.git", "example.com"),
        ("git@example.com:a/homebrew-b", "example.com"), ("https://github.com.example.com/a/homebrew-b", "github.com.example.com"),
        ("https://github.com@example.com/a/homebrew-b", "example.com"),
    ])
    func warnsAboutAnotherAddress(_ address: String, owner: String) async throws {
        let source = try #require(try await details(address))
        #expect(!source.isAtUsualAddress)
        #expect(source.owner == owner)
        #expect(source.warning?.hasPrefix("Watch out: this isn't the address") == true)
    }

    @Test(arguments: ["git@github.com:a/homebrew-b.git", "ssh://git@github.com/a/homebrew-b", "https://github.com/a/homebrew-b/"])
    func knowsOtherWaysToWriteIt(_ address: String) async throws {
        #expect(try await details(address)?.isAtUsualAddress == true)
    }

    @Test func neverShowsAPassword() async throws {
        #expect(try await details("https://someone:made-up@example.com/x")?.address == "https://example.com/x")
    }

    @Test func saysWhenThereIsNoAddress() async throws {
        let none = try #require(try await details("-"))
        #expect(none.address == nil)
        #expect(none.owner == nil)
        #expect(none.warning?.hasPrefix("Homebrew has no web address") == true)
        let folder = try #require(try await details("/Users/someone/tools"))
        #expect(folder.owner == nil)
        #expect(folder.warning?.hasPrefix("This source comes from a folder") == true)
    }

    /// Without a clear address there is nothing to decide about.
    @Test func refusesWhatNobodyCanRead() async throws {
        #expect(try await details("https://ex\u{430}mple.com/x") == nil)
        #expect(try await details("https://example.com/" + String(repeating: "x", count: 300)) == nil)
    }

    @Test func knowsWhenItIsGone() async throws {
        let homebrew = try FakeHomebrew(["sources.txt": "x/y https://example.com"])
        let name = try #require(SourceName("a/b"))
        let source = try #require(await SourceDetails.read([name], using: homebrew.runner)?.first)
        #expect(!source.isHere)
    }
}

@Suite struct ApprovalsTests {
    private func approval(_ json: String, of name: String, _ kind: CatalogItem.Kind = .commandLineTool, at address: String? = nil,
                          isHere: Bool = true, whole: Bool = false) throws -> ItemSource.Approval {
        let item = try #require(UnofficialItem(kind, name))
        return try #require(Approvals(Data(json.utf8)))
            .approval(of: item, from: SourceDetails(name: item.source, isHere: isHere, address: address, isApprovedAsWhole: whole))
    }

    private let json = """
        {"taps": [], "formulae": ["a/b/c", "https://example.com/x/tools.git/d"], "casks": ["a/b/app"], "commands": []}
        """

    @Test func findsApprovals() throws {
        #expect(try approval(json, of: "a/b/c") == .item)
        // Homebrew writes everything in small letters.
        #expect(try approval(json, of: "A/B/C") == .item)
        #expect(try approval(json, of: "a/b/d") == .missing)
        // One of the other kind has nothing to do with it.
        #expect(try approval(json, of: "a/b/c", .app) == .missing)
        #expect(try approval(json, of: "a/b/app", .app) == .item)
        #expect(try approval(json, of: "a/b/d", whole: true) == .wholeSource)
        #expect(try approval(json, of: "a/b/c", isHere: false) == .sourceIsGone)
    }

    @Test func findsApprovalsByAddress() throws {
        #expect(try approval(json, of: "x/y/d", at: "https://example.com/x/tools") == .item)
        #expect(try approval(json, of: "x/y/d", at: "https://example.com/x/other") == .missing)
        #expect(try approval(json, of: "x/y/d") == .missing)
    }

    @Test func refusesOddAnswers() {
        for json in ["", "[]", "{}", #"{"formulae": []}"#, #"{"formulae": 1, "casks": []}"#] {
            #expect(Approvals(Data(json.utf8)) == nil)
        }
    }
}
