import Foundation
import Testing

@testable import BrewskiCore

/// Which updates there are, and looking for them. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct UpdateStoreTests {
    private typealias Sample = UpdateFixtures

    /// Stands still unless it is moved.
    private final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let updates: UpdateStore
    private let defaults = UpdateFixtures.defaults()
    private let clock = Clock()

    init() throws {
        let homebrew = try FakeHomebrew(UpdateFixtures.files)
        self.homebrew = homebrew
        installed = InstalledStore(queue: queue) { homebrew.runner }
        updates = UpdateStore(queue: queue, installed: installed, defaults: defaults, now: { [clock] in clock.now }) {
            homebrew.runner
        }
    }

    private func check() async throws {
        updates.check()
        #expect(updates.isChecking)
        try await eventually { !updates.isChecking }
    }

    // MARK: What is outdated

    @Test func theSameAsHomebrewSays() async throws {
        #expect(updates.items == nil)
        #expect(updates.count == 0)
        await installed.refresh()
        let items = try #require(updates.items)
        #expect(items.map(\.item.displayName)
            == ["Sample Studio", "Sample Zip", "sample-get", "sample-held", "sample-json", "sample-node"])
        #expect(items.map(\.versionText)
            == ["1.0 → 1.2", "1.0 → 1.1", "1.0 → 2.0", "1.0 → 2.0", "1.0 → 1.1", "26.15.1_2 → 26.15.1_3"])
        #expect(items.filter(\.isHeld).map(\.id) == [Sample.held])
        // Without what is held.
        #expect(updates.count == 5)
        #expect(updates.item(Sample.zip)?.newVersion == "1.1")
        #expect(updates.item(Sample.chat) == nil)
        #expect(updates.item(.init(kind: .commandLineTool, token: "sample-new")) == nil)
        // Reading only.
        #expect(try homebrew.notes("checks").isEmpty)
    }

    /// Homebrew only gives the short name of an app, also when it is from an unofficial source.
    @Test func findsAnUnofficialApp() async throws {
        try homebrew.write(InstalledFixtures.answer(casks: [
            #"{"token": "sample-pad", "full_token": "someone/apps/sample-pad", "name": ["Sample Pad"], "installed": "1.0"}"#
        ]), to: "installed.json")
        try homebrew.write("cask sample-pad 2.0\n", to: "newest.txt")
        await installed.refresh()
        let id = CatalogItem.ID(kind: .app, token: "someone/apps/sample-pad")
        #expect(updates.items?.map(\.id) == [id])
        #expect(updates.item(id)?.item.displayName == "Sample Pad")
    }

    @Test func appsThatUpdateThemselvesOnRequest() async throws {
        await installed.refresh()
        #expect(!updates.includesSelfUpdating)
        updates.includesSelfUpdating = true
        try await eventually { updates.item(Sample.chat) != nil }
        #expect(updates.item(Sample.chat)?.updatesItself == true)
        #expect(updates.count == 6)
        #expect(!updates.isCatchingUp)
        // Remembered.
        let next = UpdateStore(queue: queue, installed: installed, defaults: defaults, now: { Date() }) { nil }
        #expect(next.includesSelfUpdating)
        updates.includesSelfUpdating = false
        try await eventually { updates.item(Sample.chat) == nil }
        #expect(updates.count == 5)
    }

    /// The answer to the last question counts, not the one that comes last.
    @Test func changingTheOptionBackAndForth() async throws {
        await installed.refresh()
        for value in [true, false, true, false, true] { updates.includesSelfUpdating = value }
        try await eventually { updates.isSettled }
        #expect(updates.count == 6)
    }

    @Test(arguments: ["garbled", "breaks"])
    func anAnswerThatMakesNoSenseChangesNothing(how: String) async throws {
        await installed.refresh()
        try homebrew.write(how, to: "outdated-case")
        await installed.refresh()
        #expect(updates.readProblem != nil)
        #expect(updates.count == 5)
        try homebrew.remove("outdated-case")
        await installed.refresh()
        #expect(updates.readProblem == nil)
    }

    @Test func theCountInWords() async throws {
        #expect(updates.title == "Updates not known yet")
        await installed.refresh()
        #expect(updates.title == "5 updates")
        try homebrew.write("offline", to: "update-case")
        try await check()
        #expect(updates.title == "5 updates, last check failed")
        // None that Homebrew knows of, but it couldn't look.
        try homebrew.write("", to: "newest.txt")
        await installed.refresh()
        #expect(updates.title == "Couldn't check for updates")
        try homebrew.remove("update-case")
        #expect(updates.lastChecked == nil)
        try await check()
        #expect(updates.title == "No updates found")
        try homebrew.write("formula sample-get 2.0\n", to: "newest.txt")
        await installed.refresh()
        #expect(updates.title == "1 update")
    }

    // MARK: Checking

    @Test func getsTheNewestList() async throws {
        await installed.refresh()
        try homebrew.write(Sample.newest + "formula sample-new 4.0\n", to: "newest-next.txt")
        #expect(updates.lastChecked == nil)
        try await check()
        #expect(updates.item(.init(kind: .commandLineTool, token: "sample-new")) != nil)
        #expect(updates.lastChecked == clock.now)
        #expect(updates.checkProblem == nil)
        #expect(try homebrew.notes("checks").count == 1)
        // Nothing to look back at.
        #expect(queue.jobs.isEmpty)
        // Remembered.
        let next = UpdateStore(queue: queue, installed: installed, defaults: defaults, now: { Date() }) { nil }
        #expect(next.lastChecked == clock.now)
    }

    @Test func offlineKeepsTheOldAnswer() async throws {
        await installed.refresh()
        try await check()
        let before = clock.now
        clock.now += 100
        try homebrew.write("offline", to: "update-case")
        try await check()
        #expect(updates.checkProblem?.report == JobReport(
            "Homebrew couldn't reach the server it downloads from.",
            advice: "Check your internet connection, then try again."))
        #expect(updates.checkProblem?.words.text.contains("Could not resolve host") == true)
        #expect(updates.lastChecked == before)
        #expect(updates.count == 5)
        // Solved the next time.
        try homebrew.remove("update-case")
        try await check()
        #expect(updates.checkProblem == nil)
        #expect(updates.lastChecked == clock.now)
    }

    /// What was confirmed must not become something else while it waits.
    @Test func notWhileSomethingElseRuns() async throws {
        await installed.refresh()
        let job = queue.add("Job", BrewCommand(["slow", "600"]), using: homebrew.runner)
        #expect(!updates.canCheck)
        updates.check()
        #expect(!updates.isChecking)
        queue.cancel(job)
        _ = await job.result()
        #expect(updates.canCheck)
        #expect(try homebrew.notes("checks").isEmpty)
    }

    @Test func aStoppedCheckIsNotAProblem() async throws {
        try homebrew.write("slow", to: "update-case")
        updates.check()
        #expect(!updates.canCheck)
        try await eventually { try !homebrew.notes("checks").isEmpty }
        queue.jobs.forEach(queue.cancel)
        try await eventually { !updates.isChecking }
        #expect(updates.checkProblem == nil)
        #expect(updates.lastChecked == nil)
    }

    // MARK: By itself

    private func checksWhenDue() async throws -> Bool {
        updates.checkIfDue()
        guard updates.isChecking else { return false }
        try await eventually { !updates.isChecking }
        return true
    }

    @Test(arguments: [(UpdateSchedule.everySixHours, 6.0), (.daily, 24), (.weekly, 7 * 24)])
    func onlyWhenItIsLongAgo(schedule: UpdateSchedule, hours: Double) async throws {
        updates.schedule = schedule
        #expect(try await checksWhenDue())
        #expect(try await checksWhenDue() == false)
        clock.now += hours * 60 * 60 - 1
        #expect(try await checksWhenDue() == false)
        clock.now += 1
        #expect(try await checksWhenDue())
        // The clock was wrong the last time.
        clock.now -= 24 * 60 * 60
        #expect(try await checksWhenDue())
    }

    @Test func neverIfSomeoneWantsToAsk() async throws {
        updates.schedule = .onlyWhenAsked
        #expect(try await checksWhenDue() == false)
        clock.now += 365 * 24 * 60 * 60
        #expect(try await checksWhenDue() == false)
        try await check()
        #expect(updates.lastChecked == clock.now)
    }

    /// The new choice counts from the last check, not from the moment it was made.
    @Test func anotherScheduleCountsAtOnce() async throws {
        updates.schedule = .weekly
        try await check()
        clock.now += 25 * 60 * 60
        #expect(try await checksWhenDue() == false)
        updates.schedule = .daily
        #expect(try await checksWhenDue())
    }

    @Test func theScheduleIsRemembered() {
        func next() -> UpdateStore {
            UpdateStore(queue: queue, installed: installed, defaults: defaults, now: { Date() }) { nil }
        }
        #expect(next().schedule == .everySixHours)
        for schedule in UpdateSchedule.allCases {
            updates.schedule = schedule
            #expect(next().schedule == schedule)
        }
        defaults.set("hourly", forKey: "updateSchedule")
        #expect(next().schedule == .everySixHours)
    }

    @Test func notAgainAndAgainWhileOffline() async throws {
        try homebrew.write("offline", to: "update-case")
        #expect(try await checksWhenDue())
        #expect(try await checksWhenDue() == false)
        clock.now += UpdateSchedule.retryInterval
        #expect(try await checksWhenDue())
        // By hand it is always possible.
        #expect(updates.canCheck)
    }

    @Test func notWithoutHomebrew() {
        let updates = UpdateStore(queue: queue, installed: installed, defaults: Sample.defaults(), now: { Date() }) { nil }
        #expect(!updates.canCheck)
        updates.checkIfDue()
        #expect(!updates.isChecking)
    }
}
