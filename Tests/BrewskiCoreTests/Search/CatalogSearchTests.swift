import Testing

@testable import BrewskiCore

/// Stub for issue 3.
@Suite struct CatalogSearchTests {
    private let items = SampleCatalog.items

    @Test func filterKeepsOnlyTheChosenKind() {
        let apps = CatalogSearch.results(in: items, matching: "", filter: .apps)
        let tools = CatalogSearch.results(in: items, matching: "", filter: .commandLineTools)
        #expect(!apps.isEmpty && apps.allSatisfy { $0.kind == .app })
        #expect(!tools.isEmpty && tools.allSatisfy { $0.kind == .commandLineTool })
    }

    @Test func noTextKeepsEverythingInOrder() {
        #expect(CatalogSearch.results(in: items, matching: "", filter: .all) == items)
    }
}
