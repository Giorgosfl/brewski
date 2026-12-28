import Foundation
import Synchronization
import Testing

@testable import BrewskiCore

/// Uses a stand-in for the website, a folder of its own and a clock that is moved by hand.
@Suite final class PopularItemsTests: Sendable {
    private struct State {
        var isOnline = true
        var status = 200
        var apps = PopularItemsTests.apps
        var tools = PopularItemsTests.tools
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        var requests: [URLRequest] = []
    }

    private static let apps = """
        {"category": "cask_install", "total_items": 4, "start_date": "2026-11-29", "end_date": "2026-12-29", "formulae": {
          "firefox": [{"cask": "firefox", "count": "74,390"}],
          "firefox@beta": [{"cask": "firefox@beta", "count": "80,000"}],
          "vlc": [{"cask": "vlc", "count": "16,384"}],
          "gone": [{"cask": "gone", "count": "1,016,384"}]
        }}
        """
    private static let tools = """
        {"category": "install_on_request", "formulae": {
          "git": [{"formula": "git", "count": "220,808"}, {"formula": "git --HEAD", "count": "12"}],
          "wget": [{"formula": "wget", "count": "30,209"}]
        }}
        """

    private let folder = FileManager.default.temporaryDirectory.appending(path: "PopularItemsTests-\(UUID().uuidString)")
    private let state = Mutex(State())

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private var popular: PopularItems {
        PopularItems(address: URL(string: "https://example.com/api/")!, folder: folder, now: { self.state.withLock(\.now) }) { request in
            try self.state.withLock { state in
                state.requests.append(request)
                guard state.isOnline else { throw URLError(.notConnectedToInternet) }
                let body = request.url!.path().contains("cask") ? state.apps : state.tools
                let response = HTTPURLResponse(url: request.url!, statusCode: state.status, httpVersion: nil, headerFields: nil)!
                return (Data(body.utf8), response)
            }
        }
    }

    private func pass(_ time: TimeInterval) { state.withLock { $0.now += time } }
    private var requests: [URLRequest] { state.withLock(\.requests) }

    @Test func readsTheNumbers() async throws {
        let counts = try await popular.counts()
        #expect(counts.installs(of: .init(kind: .app, token: "firefox")) == 74390)
        #expect(counts.installs(of: .init(kind: .commandLineTool, token: "git")) == 220808)
        #expect(counts.installs(of: .init(kind: .commandLineTool, token: "firefox")) == nil)
        #expect(counts.installs(of: .init(kind: .commandLineTool, token: "git --HEAD")) == nil)
        #expect(Set(requests.map { $0.url!.absoluteString }) == [
            "https://example.com/api/analytics/cask-install/homebrew-cask/30d.json",
            "https://example.com/api/analytics/install-on-request/homebrew-core/30d.json",
        ])
    }

    @Test func saysNothingAboutThisMac() async throws {
        _ = try await popular.counts()
        #expect(requests.count == 2)
        for request in requests {
            #expect(request.allHTTPHeaderFields == ["User-Agent": "Brewski", "Accept-Language": "en"])
            #expect(request.httpMethod == "GET" && request.httpBody == nil && request.url?.query() == nil)
        }
    }

    @Test func asksOnceADay() async throws {
        let first = try await popular.counts()
        pass(23 * 3600)
        #expect(try await popular.counts() == first)
        #expect(requests.count == 2)
        pass(2 * 3600)
        #expect(try await popular.counts().loadedAt > first.loadedAt)
        #expect(requests.count == 4)
    }

    @Test func anOlderCopyHelpsOutForAWeek() async throws {
        let first = try await popular.counts()
        state.withLock { $0.isOnline = false }
        pass(6 * 24 * 3600)
        #expect(try await popular.counts() == first)
        pass(2 * 24 * 3600)
        await #expect(throws: URLError.self) { try await self.popular.counts() }
    }

    @Test func aCopyFromTheFutureIsNotTrusted() async throws {
        _ = try await popular.counts()
        pass(-30 * 24 * 3600)
        _ = try await popular.counts()
        #expect(requests.count == 4)
    }

    @Test func aDamagedCopyIsLoadedAgain() async throws {
        let first = try await popular.counts()
        try Data("{\"apps\": 1".utf8).write(to: folder.appending(path: "counts.json"))
        #expect(try await popular.counts() == first)
        #expect(requests.count == 4)
    }

    @Test(arguments: [
        "", "<html>Sign in</html>", "[]", "{}", "{\"formulae\": []}", "{\"formulae\": {}}",
        "{\"formulae\": {\"a\": [{\"cask\": \"a\", \"count\": \"many\"}]}}",
        "{\"formulae\": {\"a\": [{\"cask\": \"a\", \"count\": \"-3\"}]}}",
        "{\"formulae\": {\"a\": {\"cask\": \"a\", \"count\": \"3\"}}}",
    ])
    func aBrokenAnswerIsNoAnswer(body: String) async {
        state.withLock { $0.apps = body }
        await #expect(throws: PopularItems.Failure.unreadable) { try await self.popular.counts() }
    }

    @Test func oneBrokenEntryDoesNotSpoilTheRest() {
        let body = """
            {"formulae": {"a": [{"cask": "a", "count": "1,200"}, {"count": "7"}], "b": "?", "c": [{"cask": "c", "count": 5}], "d": [{"cask": 3, "count": "4"}]}}
            """
        #expect(PopularItems.counts(from: Data(body.utf8), nameKey: "cask") == ["a": 1200, "c": 5])
    }

    @Test func keepsOnlyTheMostInstalled() {
        let entries = (1...3000).map { "\"t\($0)\": [{\"cask\": \"t\($0)\", \"count\": \"\($0)\"}]" }.joined(separator: ",")
        let counts = PopularItems.counts(from: Data("{\"formulae\": {\(entries)}}".utf8), nameKey: "cask")
        #expect(counts.count == PopularItems.kept)
        #expect(counts.values.min() == 501)
    }

    @Test func aRefusalIsAnError() async {
        state.withLock { $0.status = 404 }
        await #expect(throws: PopularItems.Failure.unexpectedStatus(404)) { try await self.popular.counts() }
    }

    @Test func theTopLeavesOutWhatIsGoneAndRepeats() async throws {
        let contents = CatalogContents(items: [
            .app("firefox"), .app("firefox@beta"), .app("vlc"), .tool("git", isGone: true), .tool("wget"),
        ])
        let top = try await popular.counts().top(3, in: contents)
        // The beta is installed more here, but firefox is one thing.
        #expect(top.apps.map(\.token) == ["firefox", "vlc"])
        #expect(top.tools.map(\.token) == ["wget"])
        #expect(try await popular.counts().top(1, in: contents).apps.count == 1)
    }

    @Test func sortingKeepsTheOrderOfTheUnknown() async throws {
        let ids = ["zz", "vlc", "aa", "firefox"].map { CatalogItem.ID(kind: .app, token: $0) }
        #expect(try await popular.counts().sorted(ids).map(\.token) == ["firefox", "vlc", "zz", "aa"])
    }
}

@MainActor @Suite struct PopularStoreTests {
    @Test func failsOnlyWhenThereIsNothingToShow() async {
        let answers = Mutex<[PopularCounts?]>([
            nil, PopularCounts(apps: ["a": 1], tools: [:], loadedAt: .distantPast), nil,
        ])
        let store = PopularStore {
            guard let answer = answers.withLock({ $0.removeFirst() }) else { throw URLError(.timedOut) }
            return answer
        }
        guard case .loading = store.state else { Issue.record("Not loading"); return }
        await store.refresh()
        guard case .failed = store.state else { Issue.record("Not failed"); return }
        await store.refresh()
        #expect(store.counts?.apps == ["a": 1])
        await store.refresh()
        #expect(store.counts?.apps == ["a": 1])
        #expect(!store.isLoading)
    }
}
