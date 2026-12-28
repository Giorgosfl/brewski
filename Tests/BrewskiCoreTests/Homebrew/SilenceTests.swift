import Foundation
import Testing

@testable import BrewskiCore

/// Commands that say nothing for a long time.
@MainActor @Suite(.timeLimit(.minutes(1))) struct SilenceTests {
    /// Only moves when a test says so. How busy the Mac is then makes no difference.
    @MainActor private final class Clock {
        private(set) var now = SuspendingClock.now
        func advance(_ seconds: Int) { now += .seconds(seconds) }
    }

    private func queue(quietLimit: Duration) -> BrewQueue {
        BrewQueue(updateInterval: .milliseconds(10), quietLimit: quietLimit)
    }

    private func queue(_ clock: Clock) -> BrewQueue {
        BrewQueue(updateInterval: .milliseconds(10), quietLimit: .seconds(180), now: { clock.now })
    }

    /// Says so, and leaves it to the person: it goes on until someone cancels it.
    @Test func saysWhenNothingIsHeard() async throws {
        let clock = Clock()
        let queue = queue(clock)
        let job = queue.add("Try", BrewCommand(["silent"]), using: FakeBrew.runner())
        try await eventually { !job.output.isEmpty }
        clock.advance(179)
        try await Task.sleep(for: .milliseconds(100))
        #expect(job.quietText == nil)
        clock.advance(2)
        try await eventually { job.quietText != nil }
        #expect(job.quietText?.hasPrefix("Nothing heard from Homebrew for 3 minutes. That can be normal") == true)
        try await Task.sleep(for: .milliseconds(100))
        #expect(job.state == .running)
        queue.cancel(job)
        #expect(await job.result().outcome == .cancelled)
        #expect(job.quietText == nil)
    }

    /// Longer than the limit in all, but never at a stretch.
    @Test func noAlarmWhileItTalks() async throws {
        let clock = Clock()
        let talker = try Talker()
        defer { talker.cleanUp() }
        let job = queue(clock).add("Try", BrewCommand([]), using: talker.runner)
        for step in 1...5 {
            clock.advance(100)
            try talker.say(step)
            try await eventually { job.output.text.contains("Step \(step)") }
            #expect(job.quietTime == nil)
        }
        #expect(await job.result().outcome == .succeeded)
    }

    @Test func endsOnceItSaysSomethingAgain() async throws {
        let clock = Clock()
        let talker = try Talker()
        defer { talker.cleanUp() }
        let job = queue(clock).add("Try", BrewCommand([]), using: talker.runner)
        try await eventually { job.state == .running }
        clock.advance(200)
        try await eventually { job.quietTime != nil }
        try talker.say(1)
        try await eventually { job.output.text.contains("Step 1") }
        #expect(job.quietTime == nil)
        for step in 2...5 { try talker.say(step) }
        _ = await job.result()
    }

    /// Says five things, each only when it is told to. Gives up after a minute.
    private final class Talker {
        private let folder = FileManager.default.temporaryDirectory.appending(path: "brewski-test-\(UUID().uuidString)")
        let runner: BrewRunner

        init() throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let program = folder.appending(path: "brew")
            try """
            #!/bin/bash
            for step in 1 2 3 4 5; do
                until [[ -e "$(dirname "$0")/$step" ]]; do
                    if ((SECONDS > 60)); then exit 1; fi
                    sleep 0.02
                done
                echo "Step $step"
            done
            """.write(to: program, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
            runner = BrewRunner(executable: program)
        }

        func cleanUp() { try? FileManager.default.removeItem(at: folder) }

        func say(_ step: Int) throws { try Data().write(to: folder.appending(path: String(step))) }
    }

    /// Also while it looks at something first, before the real command.
    @Test func noticesItWhileDeciding() async throws {
        let queue = queue(quietLimit: .milliseconds(100))
        let job = queue.add("Try", BrewCommand(["succeed"]), using: FakeBrew.runner(), decide: {
            try? await Task.sleep(for: .seconds(600))
            return nil
        })
        try await eventually { job.quietTime != nil }
        queue.cancel(job)
        try await eventually { job.outcome == .cancelled }
        #expect(!job.canRetry)
    }

    @Test func aWaitingJobIsNotSilent() async throws {
        let queue = queue(quietLimit: .milliseconds(100))
        let first = queue.add("First", BrewCommand(["silent"]), using: FakeBrew.runner())
        let second = queue.add("Second", BrewCommand(["succeed"]), using: FakeBrew.runner())
        try await eventually { first.quietTime != nil }
        #expect(second.quietTime == nil)
        queue.cancel(second)
        queue.cancel(first)
        _ = await first.result()
    }

    /// Reading what is installed can hang too. Then someone can begin again.
    @Test func aSlowRead() async throws {
        let homebrew = try FakeHomebrew(["installed.json": InstalledFixtures.answer(casks: [InstalledFixtures.app]), "delay": "600"])
        let store = InstalledStore(queue: BrewQueue(updateInterval: .milliseconds(10)), patience: .milliseconds(200)) { homebrew.runner }
        store.startRefresh()
        try await eventually { store.isTakingLong }
        try homebrew.remove("delay")
        store.startOver()
        try await eventually { store.contents != nil }
        try await eventually { !store.isTakingLong }
    }
}
