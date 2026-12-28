import Foundation
import Testing

@testable import BrewskiCore

/// When the store reads, and what it keeps. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct InstalledStoreTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let store: InstalledStore
    private let node = CatalogItem.ID(kind: .commandLineTool, token: "sample-node")
    private let browser = CatalogItem.ID(kind: .app, token: "sample-browser")

    private static let onlyTool = InstalledFixtures.answer(formulae: [InstalledFixtures.chosenTool])
    private static let toolAndApp = InstalledFixtures.answer(
        formulae: [InstalledFixtures.chosenTool], casks: [InstalledFixtures.app])

    init() throws {
        let homebrew = try FakeHomebrew(["installed.json": Self.onlyTool, "reads": ""])
        self.homebrew = homebrew
        store = InstalledStore(queue: queue) { homebrew.runner }
    }

    /// A job that changes what is installed.
    private func change(to answer: String, exitCode: Int = 0) throws -> BrewJob {
        let next = homebrew.folder.appending(path: "next")
        try FileManager.default.createDirectory(at: next, withIntermediateDirectories: true)
        try Data(answer.utf8).write(to: next.appending(path: "installed.json"))
        return queue.add("Change", BrewCommand(["becomes", next.path, "\(exitCode)"]), using: homebrew.runner)
    }

    @Test func unknownUntilRead() async {
        #expect(store.state(of: node) == .unknown)
        #expect(store.contents == nil)
        await store.refresh()
        #expect(store.item(node)?.version == "26.15.1_2")
        #expect(store.state(of: browser) == .notInstalled)
        #expect(!store.isRefreshing)
        #expect(store.problem == nil)
    }

    @Test func withoutHomebrewNothingIsKnown() async {
        let store = InstalledStore(queue: queue) { nil }
        await store.refresh()
        #expect(store.contents == nil)
        #expect(store.state(of: node) == .unknown)
        #expect(!store.isRefreshing)
    }

    @Test func aFailedReadKeepsWhatWasThere() async throws {
        try homebrew.remove("installed.json")
        await store.refresh()
        #expect(store.contents == nil)
        #expect(store.state(of: node) == .unknown)
        #expect(store.problem?.report.message == "Homebrew says: “nothing to read”.")

        try homebrew.write(Self.onlyTool, to: "installed.json")
        await store.refresh()
        #expect(store.problem == nil)
        let before = store.contents

        try homebrew.write("not an answer", to: "installed.json")
        await store.refresh()
        #expect(store.problem != nil)
        #expect(store.contents == before)
        #expect(store.item(node) != nil)
    }

    @Test func aChangeMadeElsewhereAppearsAfterARefresh() async throws {
        await store.refresh()
        #expect(store.item(browser) == nil)
        try homebrew.write(Self.toolAndApp, to: "installed.json")
        await store.refresh()
        #expect(store.item(browser) != nil)
        try homebrew.write(InstalledFixtures.answer(), to: "installed.json")
        await store.refresh()
        #expect(store.contents?.isEmpty == true)
        #expect(store.state(of: node) == .notInstalled)
    }

    // MARK: Jobs

    @Test(arguments: [0, 1]) func readsAgainAfterAJob(exitCode: Int) async throws {
        await store.refresh()
        let job = try change(to: Self.toolAndApp, exitCode: exitCode)
        let outcome = await job.result().outcome
        #expect(outcome == (exitCode == 0 ? .succeeded : .failed(exitCode: 1)))
        // There is no moment at which the job is over and its effect simply isn't there.
        #expect(store.isCatchingUp)
        #expect(store.isRefreshing)
        #expect(store.item(browser) == nil)
        try await eventually { !store.isCatchingUp }
        #expect(store.item(browser) != nil)
        #expect(!store.isRefreshing)
    }

    @Test func readsAgainAfterACancelledJob() async throws {
        await store.refresh()
        let job = queue.add("Job", BrewCommand(["slow", "600", "0.02"]), using: homebrew.runner)
        try await eventually { !job.output.isEmpty }
        #expect(!store.isCatchingUp)
        try homebrew.write(Self.toolAndApp, to: "installed.json")
        queue.cancel(job)
        #expect(await job.result().outcome == .cancelled)
        #expect(store.isCatchingUp)
        try await eventually { store.item(browser) != nil }
    }

    @Test func catchingUpAfterAJobGivesItsEffect() async throws {
        let job = try change(to: Self.toolAndApp)
        _ = await job.result()
        await store.catchUp()
        #expect(!store.isCatchingUp)
        #expect(store.item(browser) != nil)
        // It waited for the read the job caused, and didn't start another.
        #expect(try homebrew.readCount == 1)
    }

    @Test func quittingReadsNothing() async throws {
        let job = queue.add("Job", BrewCommand(["slow", "600", "0.02"]), using: homebrew.runner)
        let waiting = queue.add("Waiting", BrewCommand(["succeed"]), using: homebrew.runner)
        await queue.close()
        #expect(job.outcome == .cancelled)
        #expect(waiting.outcome == .cancelled)
        #expect(!store.isRefreshing)
        #expect(try homebrew.readCount == 0)
    }

    /// Reading fails a moment before Brewski knows that Homebrew is gone. After that it isn't a problem of the list.
    @Test func aFailureIsForgottenOnceHomebrewIsGone() async throws {
        var runner: BrewRunner? = homebrew.runner
        let store = InstalledStore(queue: queue) { runner }
        await store.refresh()
        try homebrew.write("not json", to: "installed.json")
        await store.refresh()
        #expect(store.problem != nil)
        runner = nil
        await store.refresh()
        #expect(store.problem == nil)
        #expect(store.contents != nil)
    }

    // MARK: Many at once

    @Test func aReadIsNeverOlderThanTheCall() async throws {
        try homebrew.write("0.3", to: "delay")
        let first = store.startRefresh()
        // The first one has its answer by now, but hasn't given it yet.
        try await eventually { try homebrew.readCount == 1 }
        try homebrew.write(Self.toolAndApp, to: "installed.json")
        async let second: Void = store.refresh()
        await first.value
        #expect(store.item(browser) == nil)
        #expect(store.isRefreshing)
        await second
        #expect(store.item(browser) != nil)
    }

    @Test func manyCallsShareAFewReads() async throws {
        try homebrew.write("0.1", to: "delay")
        let first = store.startRefresh()
        try await eventually { try homebrew.readCount == 1 }
        let others = (1...50).map { _ in store.startRefresh() }
        await first.value
        for other in others { await other.value }
        #expect(try homebrew.readCount == 2)
        #expect(!store.isRefreshing)
    }
}
