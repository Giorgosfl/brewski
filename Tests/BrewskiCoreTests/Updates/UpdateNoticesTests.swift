import Foundation
import Testing

@testable import BrewskiCore

/// When there is a notification about updates. Homebrew is `scripts/fake-brew`, and macOS is `Desk`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct UpdateNoticesTests {
    private typealias Sample = UpdateFixtures

    private final class Desk: NotificationDesk {
        var answer = true
        /// What System Settings says. `nil` until someone was asked.
        var allowed: Bool?
        private(set) var askCount = 0
        private(set) var shown: [(title: String, text: String)] = []
        private(set) var isShowing = false

        func isAllowed() async -> Bool? { allowed }
        func ask() async -> Bool {
            askCount += 1
            allowed = allowed ?? answer
            return allowed!
        }
        func show(title: String, text: String) {
            shown.append((title, text))
            isShowing = true
        }
        func takeAway() { isShowing = false }
    }

    private final class Front { var isInFront = true }

    private let homebrew: FakeHomebrew
    private let updates: UpdateStore
    private let notices: UpdateNotices
    private let installed: InstalledStore
    private let desk = Desk()
    private let front = Front()
    private let defaults = UpdateFixtures.defaults()

    init() throws {
        let homebrew = try FakeHomebrew(UpdateFixtures.files)
        self.homebrew = homebrew
        let queue = BrewQueue(updateInterval: .milliseconds(10))
        installed = InstalledStore(queue: queue) { homebrew.runner }
        updates = UpdateStore(queue: queue, installed: installed, defaults: defaults, now: { Date() }) { homebrew.runner }
        notices = UpdateNotices(updates: updates, desk: desk, defaults: defaults) { [front] in front.isInFront }
    }

    private func check(finding newest: String? = nil) async throws {
        if let newest { try homebrew.write(newest, to: "newest-next.txt") }
        updates.check()
        try await eventually { !updates.isChecking }
    }

    /// Turned on while the window showed what there is, and then went to another app.
    private func turnOnAndLeave() async {
        await installed.refresh()
        await notices.turnOn()
        front.isInFront = false
        notices.sawUpdates()
    }

    // MARK: Permission

    @Test func offAndNothingAskedUntilSomeoneTurnsItOn() async throws {
        #expect(!notices.isOn)
        front.isInFront = false
        await notices.lookAtPermission()
        try await check()
        #expect(updates.count == 5)
        #expect(desk.askCount == 0)
        #expect(desk.shown.isEmpty)
        await notices.turnOn()
        #expect(notices.isOn)
        #expect(desk.askCount == 1)
    }

    @Test func staysOffWhenRefused() async throws {
        desk.answer = false
        await notices.turnOn()
        #expect(!notices.isOn)
        #expect(notices.isRefused)
        front.isInFront = false
        try await check()
        #expect(desk.shown.isEmpty)
        // Allowed in System Settings after all.
        desk.allowed = true
        await notices.lookAtPermission()
        #expect(!notices.isRefused)
        await notices.turnOn()
        #expect(notices.isOn)
    }

    @Test func noticesThatItWasForbiddenLater() async {
        await notices.turnOn()
        desk.allowed = false
        await notices.lookAtPermission()
        #expect(notices.isOn)
        #expect(notices.isRefused)
    }

    @Test func isRemembered() async {
        func next() -> UpdateNotices { UpdateNotices(updates: updates, desk: desk, defaults: defaults) { false } }
        await notices.turnOn()
        #expect(next().isOn)
        notices.turnOff()
        #expect(!next().isOn)
    }

    // MARK: What is new

    @Test func whatWasThereAlreadyIsNotNew() async throws {
        await turnOnAndLeave()
        try await check()
        #expect(updates.count == 5)
        #expect(desk.shown.isEmpty)
    }

    @Test func onlyWhatIsNewSinceTheLastOne() async throws {
        await turnOnAndLeave()
        try await check(finding: Sample.newest + "formula sample-new 4.0\n")
        #expect(desk.shown.map(\.title) == ["1 new update"])
        #expect(desk.shown.last?.text == "For sample-new. Nothing is installed until you say so.")
        // The same ones again.
        try await check()
        #expect(desk.shown.count == 1)
        // An even newer version of one of them, and one that had none.
        let next = Sample.newest.replacing("sample-get 2.0", with: "sample-get 2.1") + "formula sample-new 4.0\nformula sample-ssl 1.1\n"
        try await check(finding: next)
        #expect(desk.shown.map(\.title) == ["1 new update", "2 new updates"])
        #expect(desk.shown.last?.text.hasPrefix("For sample-get and sample-ssl.") == true)
    }

    @Test func notWhileBrewskiIsInFront() async throws {
        await installed.refresh()
        await notices.turnOn()
        let newest = Sample.newest + "formula sample-new 4.0\n"
        try await check(finding: newest)
        #expect(desk.shown.isEmpty)
        // It was in the window, so it isn't new later either.
        front.isInFront = false
        try await check()
        #expect(desk.shown.isEmpty)
    }

    @Test func notForWhatIsHeld() async throws {
        await turnOnAndLeave()
        try await check(finding: Sample.newest.replacing("sample-held 2.0", with: "sample-held 3.0"))
        #expect(updates.item(Sample.held)?.newVersion == "3.0")
        #expect(desk.shown.isEmpty)
    }

    @Test func notAfterACheckThatFailed() async throws {
        await turnOnAndLeave()
        try homebrew.write("offline", to: "update-case")
        try await check()
        #expect(updates.checkProblem != nil)
        #expect(desk.shown.isEmpty)
    }

    /// Someone who quit in between shouldn't hear the same thing twice.
    @Test func knownOnesAreRemembered() async throws {
        await turnOnAndLeave()
        try await check(finding: Sample.newest + "formula sample-new 4.0\n")
        #expect(desk.shown.count == 1)
        let again = UpdateNotices(updates: updates, desk: desk, defaults: defaults) { false }
        try await check()
        #expect(again.isOn)
        #expect(desk.shown.count == 1)
    }

    @Test func goesAwayWhenSomeoneComesToBrewski() async throws {
        await turnOnAndLeave()
        try await check(finding: Sample.newest + "formula sample-new 4.0\n")
        #expect(desk.isShowing)
        notices.sawUpdates()
        #expect(!desk.isShowing)
    }
}
