import Testing

@testable import BrewskiCore

@MainActor @Suite struct SearchModelTests {
    private let items = SampleCatalog.items

    @Test func hasNoResultsUntilTheFirstSearch() async {
        let model = SearchModel()
        #expect(model.results == nil)
        await model.run(over: items)
        #expect(model.results == items)
    }

    /// Otherwise "nothing found" would flash up when the catalog arrives.
    @Test func anEmptyCatalogIsNotAnEmptyResult() async {
        let model = SearchModel()
        await model.run(over: [])
        #expect(model.results == nil)
    }

    @Test func usesTheTextTheFilterAndTheNewestCatalog() async {
        let model = SearchModel()
        model.text = "sample-twin"
        model.filter = .commandLineTools
        await model.run(over: items)
        #expect(model.results == [SampleCatalog.sameNameTool])

        await model.run(over: [SampleCatalog.git])
        #expect(model.results == [])
    }

    // MARK: Opening an item from elsewhere

    @Test func revealingEmptiesASearchThatHidesIt() async {
        let model = SearchModel()
        model.text = "firefox"
        model.filter = .apps
        await model.run(over: items)
        #expect(model.isHiding(SampleCatalog.git.id))

        model.reveal(SampleCatalog.git.id)
        #expect(model.text.isEmpty)
        #expect(model.filter == .all)
        // The results are still those of before, which says nothing about the new question.
        #expect(!model.isHiding(SampleCatalog.git.id))
        await model.run(over: items)
        #expect(model.results?.contains(SampleCatalog.git) == true)
    }

    @Test func revealingLeavesASearchThatShowsIt() async {
        let model = SearchModel()
        model.text = "firefox"
        model.filter = .apps
        await model.run(over: items)
        model.reveal(SampleCatalog.firefox.id)
        #expect(model.text == "firefox")
        #expect(model.filter == .apps)
    }

    @Test func revealingKeepsAFilterThatFits() async {
        let model = SearchModel()
        model.text = "git"
        model.filter = .apps
        await model.run(over: items)
        model.reveal(SampleCatalog.firefox.id)
        #expect(model.text.isEmpty)
        #expect(model.filter == .apps)
    }

    /// Typed, but not looked up yet: then there is no telling whether it would be in there.
    @Test func revealingWhileSomeoneTypes() async {
        let model = SearchModel()
        await model.run(over: items)
        model.text = "wget"
        model.reveal(SampleCatalog.firefox.id)
        #expect(model.text.isEmpty)
    }

    @Test func countsWhatTheFilterHides() async {
        let model = SearchModel()
        model.text = "firefox"
        model.filter = .commandLineTools
        await model.run(over: items)
        #expect(model.results == [])
        #expect(model.outcome?.hiddenByFilter == 1)

        model.text = "nonsense"
        await model.run(over: items)
        #expect(model.outcome?.hiddenByFilter == 0)
    }

    @Test func anOlderSearchNeverReplacesANewerResult() async {
        let gate = Gate()
        let model = SearchModel { search, text, filter in
            // The older search ignores being cancelled and finishes last.
            if text == "git" { await gate.wait() }
            return try search.results(matching: text, filter: filter)
        }
        model.text = "git"
        let older = Task { await model.run(over: items) }
        await gate.waitUntilReached()

        model.text = "wget"
        await model.run(over: items)
        #expect(model.results == [SampleCatalog.wget])

        await gate.open()
        await older.value
        #expect(model.results == [SampleCatalog.wget])
    }

    @Test func aCancelledSearchChangesNothing() async {
        let gate = Gate()
        let model = SearchModel { search, text, filter in
            if text == "git" { await gate.wait() }
            return try search.results(matching: text, filter: filter)
        }
        await model.run(over: items)
        model.text = "git"
        let run = Task { await model.run(over: items) }
        await gate.waitUntilReached()
        run.cancel()
        await gate.open()
        await run.value
        #expect(model.results == items)
    }

    @Test func typingOnSearchesOnlyForTheLastText() async {
        let gate = Gate()
        let log = Log()
        let model = SearchModel(pause: { await gate.wait() }) { search, text, filter in
            await log.add(text)
            return try search.results(matching: text, filter: filter)
        }
        model.text = "fire"
        let older = Task { await model.run(over: items) }
        await gate.waitUntilReached()

        model.text = "firefox"
        older.cancel()
        let newer = Task { await model.run(over: items) }
        await gate.open()
        await older.value
        await newer.value
        #expect(await log.entries == ["firefox"])
        #expect(model.outcome?.text == "firefox")
    }

    @Test func onlyTypingWaitsForAPause() async {
        let log = Log()
        let model = SearchModel(pause: { await log.add("pause") }) { try $0.results(matching: $1, filter: $2) }
        await model.run(over: items)
        #expect(await log.entries.isEmpty)

        model.text = "firefox"
        await model.run(over: items)
        #expect(await log.entries.count == 1)

        model.filter = .apps
        await model.run(over: items)
        await model.run(over: [SampleCatalog.git])
        model.text = ""
        await model.run(over: items)
        #expect(await log.entries.count == 1)
    }
}

private actor Log {
    private(set) var entries: [String] = []

    func add(_ entry: String) {
        entries.append(entry)
    }
}

/// Holds a search back until the test lets it go.
private actor Gate {
    private var isOpen = false
    private var isReached = false
    private var held: [CheckedContinuation<Void, Never>] = []
    private var watching: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        isReached = true
        watching.forEach { $0.resume() }
        watching = []
        if !isOpen { await withCheckedContinuation { held.append($0) } }
    }

    func waitUntilReached() async {
        if !isReached { await withCheckedContinuation { watching.append($0) } }
    }

    func open() {
        isOpen = true
        held.forEach { $0.resume() }
        held = []
    }
}
