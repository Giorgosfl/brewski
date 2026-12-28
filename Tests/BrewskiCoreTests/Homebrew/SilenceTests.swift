import Foundation
import Testing

@testable import BrewskiCore

/// Commands that say nothing for a long time.
@MainActor @Suite(.timeLimit(.minutes(1))) struct SilenceTests {
    private func queue(quietLimit: Duration) -> BrewQueue {
        BrewQueue(updateInterval: .milliseconds(10), quietLimit: quietLimit)
    }

    /// Says so, and leaves it to the person: it goes on until someone cancels it.
    @Test func saysWhenNothingIsHeard() async throws {
        let queue = queue(quietLimit: .milliseconds(200))
        let job = queue.add("Try", BrewCommand(["silent"]), using: FakeBrew.runner())
        try await eventually { !job.output.isEmpty }
        #expect(job.quietText == nil)
        try await eventually { job.quietText != nil }
        #expect(job.quietText?.hasPrefix("Nothing heard from Homebrew for a while. That can be normal") == true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(job.state == .running)
        queue.cancel(job)
        #expect(await job.result().outcome == .cancelled)
        #expect(job.quietText == nil)
    }

    @Test func noAlarmWhileItTalks() async throws {
        let job = queue(quietLimit: .seconds(1)).add("Try", BrewCommand(["slow", "20", "0.1"]), using: FakeBrew.runner())
        try await eventually {
            #expect(job.quietTime == nil)
            return job.outcome != nil
        }
    }

    @Test func endsOnceItSaysSomethingAgain() async throws {
        let job = queue(quietLimit: .milliseconds(100)).add("Try", BrewCommand(["slow", "2", "0.8"]), using: FakeBrew.runner())
        try await eventually { job.quietTime != nil }
        try await eventually { job.output.text.contains("Step 2") }
        #expect(job.quietTime == nil)
        _ = await job.result()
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
