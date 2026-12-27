import Foundation
import Synchronization
import Testing

@testable import BrewskiCore

/// Uses a stand-in for the website and a folder of its own, so nothing here goes online.
@Suite final class HomebrewCatalogTests {
    /// Answers like the website: "unchanged" when the ETag matches, the fixture otherwise.
    private final class Website: Sendable {
        struct State {
            var isOnline = true
            var status = 200
            var etag = "W/\"one\""
            var body: Data?
            var requests: [URLRequest] = []
        }

        let state = Mutex(State())

        func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
            try state.withLock { state in
                state.requests.append(request)
                guard state.isOnline else { throw URLError(.notConnectedToInternet) }
                let unchanged = request.value(forHTTPHeaderField: "If-None-Match") == state.etag
                let status = unchanged ? 304 : state.status
                let isApps = request.url?.lastPathComponent == "cask.json"
                let body = state.body ?? CatalogFixtures.data(for: isApps ? .app : .commandLineTool)
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Etag": state.etag]
                )!
                return (status == 200 ? body : Data(), response)
            }
        }
    }

    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "HomebrewCatalogTests-\(UUID().uuidString)")
    private let website = Website()
    private let catalog: HomebrewCatalog

    init() {
        catalog = HomebrewCatalog(address: URL(string: "https://example.com/api/")!, folder: folder) { [website] in
            try website.answer($0)
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func savedFile(_ kind: CatalogItem.Kind) -> URL {
        SavedCatalogs(folder: folder).file(for: kind)
    }

    @Test(arguments: [(CatalogItem.Kind.app, "cask.json"), (.commandLineTool, "formula.json")])
    func downloadsAndSaves(kind: CatalogItem.Kind, file: String) async throws {
        #expect(await catalog.savedCatalog(of: kind) == nil)
        let latest = try await catalog.latestCatalog(of: kind)
        #expect(latest.kind == kind)
        #expect(!latest.items.isEmpty)
        #expect(await catalog.savedCatalog(of: kind)?.items == latest.items)

        let requests = website.state.withLock { $0.requests }
        #expect(requests.map(\.url?.absoluteString) == ["https://example.com/api/\(file)"])
        #expect(requests[0].value(forHTTPHeaderField: "If-None-Match") == nil)
    }

    @Test func unchangedCatalogIsNotDownloadedAgain() async throws {
        let first = try await catalog.latestCatalog(of: .app)
        // Pretend that was long ago, to see the date move.
        SavedCatalogs(folder: folder).markChecked(.app, at: Date(timeIntervalSince1970: 1_000_000))
        // A download would now fail, so this only works if the saved copy is used.
        website.state.withLock { $0.body = Data() }

        let second = try await catalog.latestCatalog(of: .app)
        #expect(second.items == first.items)
        #expect(second.checkedAt >= first.checkedAt)
        let savedAt = try #require(await catalog.savedCatalog(of: .app)?.checkedAt)
        #expect(abs(savedAt.timeIntervalSince(second.checkedAt)) < 1)
        #expect(website.state.withLock { $0.requests.last?.value(forHTTPHeaderField: "If-None-Match") } == "W/\"one\"")
    }

    @Test func changedCatalogReplacesTheSavedCopy() async throws {
        _ = try await catalog.latestCatalog(of: .app)
        website.state.withLock {
            $0.etag = "W/\"two\""
            $0.body = Data(#"[{"token": "new", "name": ["New"]}]"#.utf8)
        }
        #expect(try await catalog.latestCatalog(of: .app).items.map(\.token) == ["new"])
        #expect(await catalog.savedCatalog(of: .app)?.items.map(\.token) == ["new"])
    }

    @Test func offlineWithASavedCopyStillHasTheCopy() async throws {
        let first = try await catalog.latestCatalog(of: .app)
        website.state.withLock { $0.isOnline = false }
        await #expect(throws: URLError.self) { try await self.catalog.latestCatalog(of: .app) }
        #expect(await catalog.savedCatalog(of: .app)?.items == first.items)
    }

    @Test func offlineWithoutASavedCopyIsAnError() async {
        website.state.withLock { $0.isOnline = false }
        #expect(await catalog.savedCatalog(of: .app) == nil)
        await #expect(throws: URLError.self) { try await self.catalog.latestCatalog(of: .app) }
    }

    @Test(arguments: ["", "{\"format\": 1, \"ite", "[]", "{\"format\": 0, \"etag\": \"W/\\\"one\\\"\", \"items\": []}"])
    func damagedSavedCopyCountsAsNone(contents: String) async throws {
        let first = try await catalog.latestCatalog(of: .app)
        try Data(contents.utf8).write(to: savedFile(.app))
        #expect(await catalog.savedCatalog(of: .app) == nil)

        // Downloads in full: asking "has it changed?" would leave nothing to show.
        #expect(try await catalog.latestCatalog(of: .app).items == first.items)
        #expect(website.state.withLock { $0.requests.last?.value(forHTTPHeaderField: "If-None-Match") } == nil)
        #expect(await catalog.savedCatalog(of: .app)?.items == first.items)
    }

    @Test(arguments: ["<html>Sign in</html>", "[]", "{}"])
    func unreadableAnswerKeepsTheSavedCopy(body: String) async throws {
        let first = try await catalog.latestCatalog(of: .app)
        website.state.withLock {
            $0.etag = "W/\"two\""
            $0.body = Data(body.utf8)
        }
        await #expect(throws: HomebrewCatalog.Failure.unreadable) { try await self.catalog.latestCatalog(of: .app) }
        #expect(await catalog.savedCatalog(of: .app)?.items == first.items)
    }

    @Test func serverErrorIsAnError() async {
        website.state.withLock { $0.status = 503 }
        await #expect(throws: HomebrewCatalog.Failure.unexpectedStatus(503)) {
            try await self.catalog.latestCatalog(of: .app)
        }
    }

    @Test func notBeingAbleToSaveStillShowsTheCatalog() async throws {
        // A file where the folder should be.
        try Data().write(to: folder)
        #expect(try await !catalog.latestCatalog(of: .app).items.isEmpty)
    }

    @Test func notesNameTheRealHomebrewFolder() async throws {
        website.state.withLock {
            $0.body = Data(#"""
                [{"name": "a", "caveats": "Add $HOMEBREW_PREFIX/bin, see $HOMEBREW_PREFIX/etc and $HOMEBREW_CELLAR/a."}]
                """#.utf8)
        }
        func catalog(in homebrewFolder: String) -> HomebrewCatalog {
            HomebrewCatalog(
                address: URL(string: "https://example.com/api/")!, folder: folder, homebrewFolder: homebrewFolder
            ) { [website] in try website.answer($0) }
        }
        let expected = "Add /opt/homebrew/bin, see /opt/homebrew/etc and /opt/homebrew/Cellar/a."
        let first = catalog(in: "/opt/homebrew")
        #expect(try await first.latestCatalog(of: .commandLineTool).items.first?.caveats == expected)
        #expect(await first.savedCatalog(of: .commandLineTool)?.items.first?.caveats == expected)
        // Unchanged on the website, so this comes from the saved copy.
        #expect(try await first.latestCatalog(of: .commandLineTool).items.first?.caveats == expected)

        // The same saved copy, read where Homebrew is somewhere else.
        let moved = await catalog(in: "/usr/local").savedCatalog(of: .commandLineTool)
        #expect(moved?.items.first?.caveats == "Add /usr/local/bin, see /usr/local/etc and /usr/local/Cellar/a.")
    }
}
