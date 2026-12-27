import Testing

@testable import BrewskiCore

@Suite struct CatalogSearchTests {
    private func tool(_ token: String, _ summary: String? = nil) -> CatalogItem {
        CatalogItem(kind: .commandLineTool, token: token, displayName: token, summary: summary)
    }

    private func app(_ token: String, _ name: String, _ summary: String? = nil) -> CatalogItem {
        CatalogItem(kind: .app, token: token, displayName: name, summary: summary)
    }

    private func tokens(
        _ text: String, in items: [CatalogItem] = SampleCatalog.items, filter: CatalogFilter = .all
    ) throws -> [String] {
        try CatalogSearch(items).results(matching: text, filter: filter).map(\.token)
    }

    // MARK: Ranking

    @Test func bestMatchesComeFirst() throws {
        let items = [
            tool("scanner", "Finds firefox profiles"),
            app("open-firefox", "Open Firefox"),
            app("firefox-beta", "Firefox Beta"),
            app("firefox", "Mozilla Firefox"),
        ]
        #expect(try tokens("firefox", in: items) == ["firefox", "firefox-beta", "open-firefox", "scanner"])
    }

    @Test func displayNameCountsAsMuchAsTheToken() throws {
        let items = [app("a", "My Zoom"), app("b", "Zoom Rooms"), app("c", "Zoom")]
        #expect(try tokens("zoom", in: items) == ["c", "b", "a"])
    }

    @Test func sameGroupKeepsTheCatalogOrder() throws {
        let items = [tool("git-z"), tool("git-a"), tool("legit-b"), tool("git-m"), tool("legit-a")]
        #expect(try tokens("git", in: items) == ["git-z", "git-a", "git-m", "legit-b", "legit-a"])
    }

    @Test func eachItemAppearsOnce() throws {
        #expect(try tokens("git", in: [tool("git", "git git")]) == ["git"])
    }

    // MARK: What counts as the same text

    @Test(arguments: ["FIREFOX", "FireFox", "  firefox \n", "fírefôx", "ｆｉｒｅｆｏｘ"])
    func ignoresCaseAccentsAndOuterSpaces(text: String) throws {
        #expect(try tokens(text) == ["firefox"])
    }

    @Test(arguments: [
        ("cafe", "Café"), ("café", "Cafe"), ("cafe\u{301}", "Café"), ("smorrebrod", "Smørrebrød"),
        ("strasse", "Straße"), ("ΑΘΗΝΑ", "Αθήνα"), ("don't", "Don’t"), ("微信", "微信"),
    ])
    func ignoresAccentsInTheCatalogToo(text: String, name: String) throws {
        #expect(try tokens(text, in: [app("found", name), app("other", "Other")]) == ["found"])
    }

    @Test(arguments: ["visual studio code", "visual-studio-code", "Visual_Studio  Code"])
    func spacesAndDashesAreTheSame(text: String) throws {
        let items = [app("visual-studio-code-insiders", "Insiders"), app("visual-studio-code", "Microsoft VS Code")]
        #expect(try tokens(text, in: items) == ["visual-studio-code", "visual-studio-code-insiders"])
    }

    // MARK: Several words

    @Test func everyWordHasToMatch() throws {
        #expect(try tokens("code editor") == ["visual-studio-code"])
        #expect(try tokens("code nonsense").isEmpty)
    }

    @Test func wordsCanBeInAnyOrderAndAnyField() throws {
        #expect(try tokens("browser mozilla") == ["firefox"])
    }

    @Test func allWordsInTheNameBeatOneInTheDescription() throws {
        let items = [app("photo", "Photo", "Editor for pictures"), app("x", "Editor of Photo Files")]
        #expect(try tokens("photo editor", in: items) == ["x", "photo"])
    }

    @Test func aMatchCannotRunFromTheNameIntoTheDescription() throws {
        #expect(try tokens("onetwo", in: [app("a", "one", "two")]).isEmpty)
    }

    // MARK: Filter and blank text

    @Test func sameNameAsAppAndTool() throws {
        let search = CatalogSearch(SampleCatalog.items)
        let app = SampleCatalog.sameNameApp
        let tool = SampleCatalog.sameNameTool
        #expect(try search.results(matching: "sample-twin", filter: .all) == [app, tool])
        #expect(try search.results(matching: "sample-twin", filter: .apps) == [app])
        #expect(try search.results(matching: "sample-twin", filter: .commandLineTools) == [tool])
    }

    @Test(arguments: ["", "   ", "\n\t"], CatalogFilter.allCases)
    func blankTextKeepsEverythingInOrder(text: String, filter: CatalogFilter) throws {
        let expected = SampleCatalog.items.filter { filter.includes($0.kind) }
        #expect(try CatalogSearch(SampleCatalog.items).results(matching: text, filter: filter) == expected)
    }

    @Test func emptyCatalog() throws {
        #expect(try tokens("git", in: []).isEmpty)
        #expect(try tokens("", in: []).isEmpty)
    }

    // MARK: Special characters

    @Test(arguments: [
        ("python@3.12", "python@3.12"), ("python 3.12", "python@3.12"), ("c++", "libc++"), ("[", "a[b"),
        (".*", "x.*y"), ("\\", "back\\slash"), ("100%", "100%"), ("🍺", "beer🍺"),
    ])
    func specialCharactersAreOrdinaryText(text: String, token: String) throws {
        let items = [tool("plain")] + ["python@3.12", "libc++", "a[b", "x.*y", "back\\slash", "100%", "beer🍺"].map { tool($0) }
        #expect(try tokens(text, in: items) == [token])
    }

    @Test func aDashBetweenWordsIsIgnored() throws {
        #expect(try tokens("mozilla - browser") == ["firefox"])
    }

    // MARK: Cancellation and speed

    @Test func stopsWhenCancelled() async {
        let search = CatalogSearch(SampleCatalog.items)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try search.results(matching: "git", filter: .all)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// The limit is far above the 50 ms aim, so a busy Mac or an unoptimised build doesn't
    /// fail it. The printed figures are the ones to look at:
    /// `swift test -c release -Xswiftc -enable-testing --filter fastEnoughForTyping`
    @Test func fastEnoughForTyping() throws {
        let items = LargeCatalog.items(count: 20_000)
        let clock = ContinuousClock()
        var search = CatalogSearch([])
        let preparing = clock.measure { search = CatalogSearch(items) }
        print("Preparing \(items.count) items: \(preparing)")

        for text in ["", "e", "fi", "firefox", "video player", "nothing matches this"] {
            var found = 0
            let times = try (0..<20).map { _ in
                try clock.measure { found = try search.results(matching: text, filter: .all).count }
            }.sorted()
            print("“\(text)”: \(found) found, median \(times[10]), slowest \(times[19])")
            #expect(times[10] < .seconds(1))
        }
    }
}
