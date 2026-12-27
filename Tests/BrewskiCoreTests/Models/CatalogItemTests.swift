import Testing

@testable import BrewskiCore

@Suite struct CatalogItemTests {
    @Test func appAndToolWithTheSameNameAreDifferentItems() {
        let app = SampleCatalog.sameNameApp
        let tool = SampleCatalog.sameNameTool
        #expect(app.token == tool.token)
        #expect(app.id != tool.id)
        #expect(app.id.description == "app:sample-twin")
    }

    @Test func sampleItemsHaveUniqueIDs() {
        #expect(Set(SampleCatalog.items.map(\.id)).count == SampleCatalog.items.count)
    }

    @Test func flagsFollowTheNotices() {
        #expect(SampleCatalog.deprecatedTool.isDeprecated)
        #expect(!SampleCatalog.deprecatedTool.isDisabled)
        #expect(SampleCatalog.disabledApp.isDisabled)
        #expect(!SampleCatalog.firefox.isDeprecated)
    }

    @Test(arguments: CatalogItem.Kind.allCases)
    func sampleCatalogHandsOutOneKind(kind: CatalogItem.Kind) async throws {
        let snapshot = try await SampleCatalog().latestCatalog(of: kind)
        #expect(snapshot.kind == kind)
        #expect(!snapshot.items.isEmpty)
        #expect(snapshot.items.allSatisfy { $0.kind == kind })
    }
}
