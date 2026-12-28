import Testing

@testable import BrewskiCore

@MainActor @Suite struct BrowseHistoryTests {
    private let search = SearchModel(find: { try $0.results(matching: $1, filter: $2) })
    private let history: BrowseHistory
    private let git = SampleCatalog.git.id
    private let firefox = SampleCatalog.firefox.id

    init() {
        history = BrowseHistory(search: search)
    }

    private func type(_ text: String) async {
        search.text = text
        history.searchChanged()
        await search.run(over: SampleCatalog.items)
    }

    @Test func goesBackStepByStep() {
        #expect(history.page == .home && !history.canGoBack)
        history.openList()
        history.open(git)
        history.open(firefox)
        // Pressing twice is once.
        history.open(firefox)
        #expect(history.page == .item(firefox) && history.pageBehind == .list)
        history.goBack()
        #expect(history.page == .item(git))
        history.goBack()
        #expect(history.page == .list)
        history.goBack()
        #expect(history.page == .home && !history.canGoBack)
        history.goBack()
        #expect(history.page == .home)
    }

    @Test func resultsLieOnTopOfThePageThatWasOpen() async {
        history.open(.browsers)
        search.text = "git"
        history.searchChanged()
        // Nothing found yet, so nothing changes yet.
        #expect(history.page == .group(.browsers))
        await search.run(over: SampleCatalog.items)
        #expect(history.page == .results)
        history.open(git)
        #expect(history.page == .item(git) && history.pageBehind == .results)
        history.goBack()
        #expect(history.page == .results && search.text == "git")
        history.goBack()
        #expect(history.page == .group(.browsers) && search.text.isEmpty)
    }

    @Test func typingLeavesTheItem() async {
        history.openList()
        history.open(git)
        history.open(firefox)
        await type("wget")
        #expect(history.page == .results)
        await type("")
        #expect(history.page == .list)
    }

    @Test func emptyingTheBoxLeavesTheItemOpen() async {
        await type("git")
        history.open(git)
        await type("")
        #expect(history.page == .item(git))
        history.goBack()
        #expect(history.page == .home)
    }

    @Test func leadsBackToTheSectionItCameFrom() {
        history.openList()
        history.open(git, isFromElsewhere: true)
        history.open(firefox)
        #expect(!history.goBack())
        #expect(history.goBack())
        #expect(history.page == .list)
    }

    @Test func choosingBrowseItselfForgetsTheSectionItCameFrom() {
        history.openList()
        history.open(git, isFromElsewhere: true)
        #expect(history.isFromElsewhere)
        history.leaveElsewhere()
        #expect(!history.isFromElsewhere)
        #expect(history.page == .list)
    }

    @Test func homeForgetsEverything() async {
        history.openList()
        await type("git")
        search.filter = .commandLineTools
        history.goHome()
        #expect(history.page == .home && search.text.isEmpty && search.filter == .all)
    }

    @Test func aListStartsWithEverything() async {
        await type("git")
        search.filter = .apps
        history.openList()
        #expect(history.page == .list && search.text.isEmpty && search.filter == .all)
    }
}
