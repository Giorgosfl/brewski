import Testing

@testable import BrewskiCore

/// Stub for issue 2.
@Suite struct HomebrewCatalogTests {
    @Test(arguments: CatalogItem.Kind.allCases)
    func hasItemsOfEachKind(kind: CatalogItem.Kind) async throws {
        let snapshot = try await HomebrewCatalog().latestCatalog(of: kind)
        #expect(!snapshot.items.isEmpty)
    }
}
