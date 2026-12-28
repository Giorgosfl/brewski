import Testing

@testable import BrewskiCore

@Suite struct CatalogGuideTests {
    private let contents = CatalogContents(items: [
        .app("firefox", "Mozilla Firefox", "Web browser"),
        .app("firefox@beta", "Mozilla Firefox", "Web browser"),
        .app("firefox@esr", "Mozilla Firefox", "Web browser"),
        .app("zen", "Zen Browser", "Gecko based web browser"),
        .app("wireshark-app", "Wireshark", "Network protocol analyzer"),
        .app("docker", "Docker"),
        .tool("wireshark", "Network analyzer"),
        .tool("python"), .tool("python@3.9"), .tool("python@3.12"), .tool("python@3.10"),
        .tool("aws-nuke"), .tool("aws-shell"), .tool("aws-vault"), .tool("aws-vault@2"), .tool("aws-sso-util"),
        .tool("the-one"), .tool("the-two"), .tool("the-three"), .tool("the-four"),
        .tool("git-lfs"), .tool("git-delta"),
        .tool("@odd"),
    ])
    private var guide: CatalogGuide { CatalogGuide(contents) }

    private func item(_ kind: CatalogItem.Kind, _ token: String) throws -> CatalogItem {
        try #require(contents.item(.init(kind: kind, token: token)))
    }

    @Test func knowsWhichCatalogItIsAbout() {
        #expect(guide.revision == contents.revision)
        #expect(CatalogGuide().revision != contents.revision)
    }

    @Test func groupsKeepTheOrderOfTheCatalog() {
        #expect(guide.items(in: .browsers).map(\.token) == ["firefox", "firefox@beta", "firefox@esr", "zen"])
        #expect(guide.items(in: .music).isEmpty)
        #expect(guide.groups(of: .init(kind: .app, token: "zen")) == [.browsers])
    }

    @Test func otherEditionsStartWithTheNormalOneAndThenTheNewest() throws {
        #expect(guide.otherEditions(of: try item(.commandLineTool, "python@3.10")).map(\.token) == ["python", "python@3.12", "python@3.9"])
        #expect(guide.otherEditions(of: try item(.app, "firefox")).map(\.token) == ["firefox@esr", "firefox@beta"])
        #expect(guide.otherEditions(of: try item(.app, "zen")).isEmpty)
        #expect(guide.otherEditions(of: try item(.commandLineTool, "@odd")).isEmpty)
    }

    @Test func theSameNameIsOnlyAboutOtherThings() throws {
        #expect(guide.others(calledLike: try item(.app, "wireshark-app")) == [.init(kind: .commandLineTool, token: "wireshark")])
        #expect(guide.others(calledLike: try item(.commandLineTool, "wireshark")) == [.init(kind: .app, token: "wireshark-app")])
        // These share a name too, but are editions of each other.
        #expect(guide.others(calledLike: try item(.app, "firefox")).isEmpty)
        // In a list of everything there they do need something to tell them apart.
        #expect(Set(guide.sharedNames.map(\.token)) == ["wireshark", "wireshark-app", "firefox", "firefox@beta", "firefox@esr"])
    }

    @Test func familiesShareTheStartOfTheirName() throws {
        let family = try #require(guide.family(of: try item(.commandLineTool, "aws-vault")))
        #expect(family.start == "aws")
        // Without its own other edition.
        #expect(family.items.map(\.token) == ["aws-nuke", "aws-shell", "aws-sso-util"])
        // A word that says nothing, too few of them, and no dash at all.
        #expect(guide.family(of: try item(.commandLineTool, "the-one")) == nil)
        #expect(guide.family(of: try item(.commandLineTool, "git-lfs")) == nil)
        #expect(guide.family(of: try item(.app, "zen")) == nil)
    }
}
