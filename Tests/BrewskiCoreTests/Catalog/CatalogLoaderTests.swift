import Foundation
import Testing

@testable import BrewskiCore

@Suite struct CatalogLoaderTests {
    /// Hands out what it is given. A kind missing from `latest` fails, as with no internet.
    private struct FakeProvider: CatalogProviding {
        var saved: [CatalogItem] = []
        var latest: [CatalogItem.Kind: [CatalogItem]] = [:]
        static let savedAt = Date(timeIntervalSince1970: 1_000_000)

        func savedCatalog(of kind: CatalogItem.Kind) async -> CatalogSnapshot? {
            let items = saved.filter { $0.kind == kind }
            return items.isEmpty ? nil : CatalogSnapshot(kind: kind, items: items, checkedAt: Self.savedAt)
        }

        func latestCatalog(of kind: CatalogItem.Kind) async throws -> CatalogSnapshot {
            guard let items = latest[kind] else { throw URLError(.notConnectedToInternet) }
            return CatalogSnapshot(kind: kind, items: items, checkedAt: Date())
        }
    }

    private let app = CatalogItem(kind: .app, token: "beta", displayName: "Beta")
    private let newApp = CatalogItem(kind: .app, token: "delta", displayName: "Delta")
    private let tool = CatalogItem(kind: .commandLineTool, token: "alpha", displayName: "alpha")
    private let otherTool = CatalogItem(kind: .commandLineTool, token: "gamma", displayName: "gamma")

    private func steps(
        _ provider: FakeProvider, from start: CatalogContents = CatalogContents()
    ) async -> [CatalogContents] {
        await CatalogLoader(provider: provider).load(from: start).reduce(into: []) { $0.append($1) }
    }

    @Test func showsTheSavedCopyFirstThenTheNewest() async throws {
        let provider = FakeProvider(saved: [app, tool], latest: [.app: [app, newApp], .commandLineTool: [tool]])
        let steps = await steps(provider)
        #expect(steps.first?.items == [tool, app])
        #expect(steps.first?.revision == 1)
        let last = try #require(steps.last)
        #expect(last.items == [tool, app, newApp])
        #expect(last.revision == 2)
        #expect(last.outOfDateSince == nil)
        #expect(last.missingKinds.isEmpty)
    }

    @Test func revisionStaysWhenNothingChanged() async {
        let steps = await steps(FakeProvider(saved: [app, tool], latest: [.app: [app], .commandLineTool: [tool]]))
        #expect(steps.map(\.revision) == [1, 1, 1])
    }

    @Test func sortsBothKindsTogetherByName() async {
        let steps = await steps(FakeProvider(latest: [.app: [newApp, app], .commandLineTool: [otherTool, tool]]))
        #expect(steps.last?.items == [tool, app, newApp, otherTool])
        #expect(steps.last?.revision == 2)
    }

    @Test func findsItemsByID() async throws {
        let twins = FakeProvider(latest: [
            .app: [SampleCatalog.sameNameApp], .commandLineTool: [SampleCatalog.sameNameTool],
        ])
        let contents = try #require(await steps(twins).last)
        #expect(contents.item(SampleCatalog.sameNameApp.id) == SampleCatalog.sameNameApp)
        #expect(contents.item(SampleCatalog.sameNameTool.id) == SampleCatalog.sameNameTool)
        #expect(contents.item(app.id) == nil)
    }

    @Test func appsWithTheSameNameAreLookAlikes() async throws {
        let normal = CatalogItem(kind: .app, token: "slack", displayName: "Slack", version: "1")
        let beta = CatalogItem(kind: .app, token: "slack@beta", displayName: "Slack", version: "2")
        let otherCase = CatalogItem(kind: .app, token: "slack@old", displayName: "SLACK")
        let provider = FakeProvider(latest: [.app: [normal, app, beta, otherCase], .commandLineTool: [tool]])
        let contents = try #require(await steps(provider).last)
        #expect(contents.lookAlikes == [normal.id, beta.id, otherCase.id])
    }

    @Test func anAppAndAToolWithTheSameNameAreNotLookAlikes() async throws {
        let toolNamedLikeTheApp = CatalogItem(kind: .commandLineTool, token: "beta", displayName: "beta")
        let provider = FakeProvider(latest: [.app: [app], .commandLineTool: [toolNamedLikeTheApp]])
        #expect(try #require(await steps(provider).last).lookAlikes.isEmpty)
    }

    @Test func lookAlikesFollowTheNewestCatalog() async throws {
        let twin = CatalogItem(kind: .app, token: "beta@preview", displayName: "Beta")
        let latest: [CatalogItem.Kind: [CatalogItem]] = [.app: [app], .commandLineTool: [tool]]
        let steps = await steps(FakeProvider(saved: [app, twin, tool], latest: latest))
        #expect(steps.first?.lookAlikes == [app.id, twin.id])
        #expect(try #require(steps.last).lookAlikes.isEmpty)
    }

    @Test func offlineShowsTheSavedCopyAsOutOfDate() async throws {
        let last = try #require(await steps(FakeProvider(saved: [app, tool])).last)
        #expect(last.items == [tool, app])
        #expect(last.outOfDateSince == FakeProvider.savedAt)
        #expect(last.missingKinds.isEmpty)
    }

    @Test func offlineWithoutASavedCopyHasNothing() async throws {
        let last = try #require(await steps(FakeProvider()).last)
        #expect(last.items.isEmpty)
        #expect(last.missingKinds == [.app, .commandLineTool])
        #expect(last.outOfDateSince == nil)
    }

    @Test func oneFailingStillShowsTheOther() async throws {
        let last = try #require(await steps(FakeProvider(latest: [.app: [app]])).last)
        #expect(last.items == [app])
        #expect(last.missingKinds == [.commandLineTool])
    }

    @Test func tryingAgainClearsTheProblem() async throws {
        let failed = try #require(await steps(FakeProvider(saved: [app])).last)
        #expect(failed.missingKinds == [.commandLineTool])
        #expect(failed.outOfDateSince != nil)

        let provider = FakeProvider(latest: [.app: [app], .commandLineTool: [tool]])
        let last = try #require(await steps(provider, from: failed).last)
        #expect(last.items == [tool, app])
        #expect(last.missingKinds.isEmpty)
        #expect(last.outOfDateSince == nil)
    }
}
