import Foundation
import Testing

@testable import BrewskiCore

/// Uses `scripts/fake-brew`, so these tests never touch the real Homebrew.
@MainActor @Suite(.timeLimit(.minutes(1))) struct BrewQueueTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10), endedLimit: 5)
    private let runner = FakeBrew.runner(politeWait: .milliseconds(500))

    private func add(_ title: String, _ arguments: String..., for item: CatalogItem.ID? = nil) -> BrewJob {
        queue.add(title, BrewCommand(arguments), for: item, using: runner)
    }

    @Test func runsOneAtATimeInOrder() async {
        let jobs = (1...4).map { add("Job \($0)", "slow", "2", "0.05") }
        #expect(queue.current === jobs[0])
        #expect(queue.waiting.map(\.title) == ["Job 2", "Job 3", "Job 4"])
        for (index, job) in jobs.enumerated() {
            #expect(await job.result().outcome == .succeeded)
            // Everything before it has ended, and nothing after it has.
            #expect(jobs[...index].allSatisfy { $0.outcome == .succeeded })
            #expect(jobs[(index + 1)...].allSatisfy { $0.outcome == nil })
        }
        #expect(!queue.isBusy)
        #expect(queue.ended.map(\.title) == ["Job 1", "Job 2", "Job 3", "Job 4"])
    }

    @Test func aFailureDoesNotStopTheRest() async {
        let missing = BrewRunner(executable: URL(filePath: "/nowhere/brew"))
        let first = add("First", "fail", "4")
        let second = queue.add("Second", BrewCommand(["succeed"]), using: missing)
        let third = add("Third", "succeed")
        #expect(await third.result().outcome == .succeeded)
        #expect(first.outcome == .failed(exitCode: 4))
        #expect(first.output.lines.last == "Error: something: it broke")
        #expect(second.outcome == .couldNotStart(message: "No such file or directory"))
    }

    @Test func aWaitingJobCanBeCancelledBeforeItStarts() async throws {
        let first = add("First", "slow", "600", "0.05")
        let second = add("Second", "succeed")
        let third = add("Third", "succeed")
        queue.cancel(second)
        #expect(second.outcome == .cancelled)
        #expect(second.output.isEmpty)
        #expect(first.state == .running)
        #expect(queue.waiting.map(\.title) == ["Third"])
        queue.cancel(first)
        #expect(first.state == .stopping)
        #expect(await third.result().outcome == .succeeded)
        #expect(first.outcome == .cancelled)
        #expect(second.output.isEmpty)
    }

    @Test func outputIsUpdatedWhileItRuns() async throws {
        let job = add("Job", "slow", "600", "0.02")
        try await eventually { job.output.lines.count > 3 }
        #expect(job.state == .running)
        queue.cancel(job)
        _ = await job.result()
    }

    @Test func findsTheJobForAnItem() async {
        let firefox = CatalogItem.ID(kind: .app, token: "firefox")
        let job = add("Install Firefox", "succeed", for: firefox)
        #expect(queue.job(for: firefox) === job)
        #expect(queue.job(for: .init(kind: .commandLineTool, token: "firefox")) == nil)
        _ = await job.result()
        #expect(queue.job(for: firefox) == nil)
    }

    @Test func closingStopsEverythingAndStartsNothingNew() async throws {
        let file = FakeBrew.temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let running = add("Running", "family", file.path)
        let waiting = add("Waiting", "succeed")
        try await eventually { running.output.text.contains("ready") }
        let helpers = try FakeBrew.processes(in: file)
        await queue.close()
        #expect(running.outcome == .cancelled)
        #expect(waiting.outcome == .cancelled)
        #expect(!queue.isBusy)
        try await eventually { !helpers.contains(where: FakeBrew.isRunning) }
        #expect(add("Late", "succeed").outcome == .cancelled)
    }

    /// Such as looking for updates.
    @Test func routineJobsLeaveNoTrace() async throws {
        let routine = queue.add("Look", BrewCommand(["slow", "600"]), using: FakeBrew.runner(), isRoutine: true)
        #expect(queue.isBusy)
        #expect(!queue.isBusyWithChanges)
        let job = add("Job", "succeed")
        #expect(queue.isBusyWithChanges)
        #expect(job.state == .waiting)
        queue.cancel(routine)
        await queue.routineJobsDone()
        #expect(routine.outcome == .cancelled)
        #expect(await job.result().outcome == .succeeded)
        #expect(queue.jobs.map(\.title) == ["Job"])
    }

    @Test func forgetsEndedJobs() async {
        let jobs = (1...8).map { add("Job \($0)", "succeed") }
        _ = await jobs[7].result()
        // The limit is applied right after a job ends.
        await Task.yield()
        #expect(queue.ended.count <= 6)
        let running = add("Running", "slow", "600")
        queue.clearEnded()
        #expect(queue.jobs.map(\.title) == ["Running"])
        await queue.close()
        #expect(running.outcome == .cancelled)
    }

    // MARK: Deciding at the last moment

    @Test func decidesWhenItIsItsTurn() async {
        let first = add("First", "slow", "2", "0.05")
        let second = queue.add("Second", BrewCommand(["fail"]), using: runner, decide: {
            #expect(first.outcome == .succeeded)
            return BrewCommand(["arguments", "changed"])
        })
        let third = add("Third", "succeed")
        #expect(await second.result().outcome == .succeeded)
        #expect(second.output.lines == ["[changed]"])
        #expect(second.command.arguments == ["arguments", "changed"])
        #expect(await third.result().outcome == .succeeded)
    }

    @Test func canDecideAgainstIt() async throws {
        let job = queue.add("Job", BrewCommand(["succeed"]), using: runner) { result in
            JobReport("\(result.outcome)")
        } decide: {
            nil
        }
        let next = add("Next", "succeed")
        #expect(await job.result().outcome == .cancelled)
        #expect(job.output.isEmpty)
        #expect(await next.result().outcome == .succeeded)
        try await eventually { job.report?.message == "cancelled" }
    }

    @Test func cancellingWhileItDecidesStartsNothing() async throws {
        let job = queue.add("Job", BrewCommand(["succeed"]), using: runner, decide: {
            // Whatever comes of it after that doesn't count.
            try? await Task.sleep(for: .seconds(600))
            return BrewCommand(["succeed"])
        })
        #expect(job.isDeciding)
        queue.cancel(job)
        #expect(job.state == .stopping)
        #expect(await job.result().outcome == .cancelled)
        #expect(!job.isDeciding)
        #expect(job.output.isEmpty)
    }
}
