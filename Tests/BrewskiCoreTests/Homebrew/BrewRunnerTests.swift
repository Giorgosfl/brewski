import Foundation
import Testing

@testable import BrewskiCore

/// Uses `scripts/fake-brew`, so these tests never touch the real Homebrew.
@Suite(.timeLimit(.minutes(1))) struct BrewRunnerTests {
    private let runner = FakeBrew.runner()

    // MARK: Results

    @Test func success() async {
        let result = await runner.run(BrewCommand(["succeed"]))
        #expect(result.outcome == .succeeded)
        #expect(result.output.lines == ["==> Fetching something", "==> Done"])
        #expect(result.output.unfinishedLine == nil)
    }

    @Test(arguments: [1, 3, 130]) func failure(code: Int32) async {
        let result = await runner.run(BrewCommand(["fail", "\(code)"]))
        #expect(result.outcome == .failed(exitCode: code))
        // Standard error is in the output too, in the order it was printed.
        #expect(result.output.lines == ["==> Fetching something", "Error: something: it broke"])
    }

    @Test func killedBySomethingElseIsAFailure() async throws {
        // A number no other test uses, to find this very command and not one of theirs.
        let run = runner.start(BrewCommand(["slow", "601", "0.05"]))
        try await eventually { run.output.text.contains("Step 1") }
        let pid = try #require(try children(running: "slow 601 0.05").first)
        kill(pid, SIGKILL)
        #expect(await run.result().outcome == .failed(exitCode: 128 + SIGKILL))
    }

    @Test func couldNotStart() async throws {
        let missing = await BrewRunner(executable: URL(filePath: "/nowhere/brew")).run(BrewCommand(["succeed"]))
        #expect(missing.outcome == .couldNotStart(message: "No such file or directory"))
        #expect(missing.output.isEmpty)

        let file = FakeBrew.temporaryFile()
        try Data("#!/bin/sh\n".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let forbidden = await BrewRunner(executable: file).run(BrewCommand([]))
        #expect(forbidden.outcome == .couldNotStart(message: "Permission denied"))
    }

    @Test func theResultCanBeAskedForAgain() async {
        let run = runner.start(BrewCommand(["succeed"]))
        #expect(await run.result().outcome == .succeeded)
        #expect(await run.result().output.lines.count == 2)
    }

    // MARK: What brew gets

    @Test func argumentsArriveExactlyAsGiven() async {
        let arguments = ["--cask", "a b", "$(touch /tmp/x)", "; echo hi", "'\"", "*", "", "é🍺"]
        let result = await runner.run(BrewCommand(["arguments"] + arguments))
        #expect(result.output.lines == arguments.map { "[\($0)]" })
    }

    @Test func environmentArrives() async {
        let command = BrewCommand(["environment"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ASK": ""])
        let lines = Set(await runner.run(command).output.lines)
        #expect(lines.isSuperset(of: ["HOMEBREW_NO_ASK=1", "HOMEBREW_NO_COLOR=1", "HOMEBREW_NO_AUTO_UPDATE=1", "TERM=dumb"]))
    }

    @Test func environmentIsMadeForAnApp() {
        let full = BrewCommand([], environment: ["SUDO_ASKPASS": "/helper", "HOMEBREW_NO_COLOR": "0"]).fullEnvironment(
            for: URL(filePath: "/opt/homebrew/bin/brew"),
            passwordProgram: "/ours",
            inherited: ["PATH": "/somewhere", "USER": "me", "HOMEBREW_PATH": "/old", "HOMEBREW_COLOR": "1"]
        )
        #expect(full["PATH"] == "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/bin:/bin:/usr/sbin:/sbin")
        #expect(full["USER"] == "me")
        #expect(full["HOME"] == NSHomeDirectory())
        #expect(full["SUDO_ASKPASS"] == "/ours")
        #expect(full["HOMEBREW_NO_COLOR"] == "1")
        #expect(full["HOMEBREW_COLOR"] == nil)
        #expect(full["HOMEBREW_PATH"] == nil)
    }

    /// Whoever started Brewski may have one set, and a command could be made with one by mistake.
    @Test func nothingGetsAPasswordProgramByItself() async {
        let command = BrewCommand(["environment"], environment: ["SUDO_ASKPASS": "/helper"])
        #expect(command.fullEnvironment(
            for: URL(filePath: "/opt/homebrew/bin/brew"), inherited: ["SUDO_ASKPASS": "/other"])["SUDO_ASKPASS"] == nil)
        #expect(await !runner.run(command).output.text.contains("SUDO_ASKPASS"))
        let reading = await runner.read(command)
        #expect(!String(decoding: reading.data, as: UTF8.self).contains("SUDO_ASKPASS"))
    }

    // MARK: Output

    @Test func outputArrivesWhileItRuns() async throws {
        let run = runner.start(BrewCommand(["slow", "600", "0.05"]))
        try await eventually { run.output.lines.count >= 3 }
        run.cancel()
        #expect(await run.result().outcome == .cancelled)
    }

    @Test func aProgressBarStaysOnOneLine() async {
        let result = await runner.run(BrewCommand(["progress", "0"]))
        #expect(result.output.lines.count == 3)
        #expect(result.output.lines[1].hasSuffix("100%"))
        #expect(result.output.lines[2] == "==> Installed")
    }

    @Test func veryLongOutputIsLimited() async {
        let result = await runner.run(BrewCommand(["many", "300000"]))
        #expect(result.outcome == .succeeded)
        #expect(result.output.lines.count <= 12_500)
        #expect(result.output.omittedLineCount + result.output.lines.count == 300_000)
        #expect(result.output.lines.last == "line 300000 of a very long output")
    }

    @Test func readingKeepsDataApartFromMessages() async {
        let reading = await runner.read(BrewCommand(["fail"]))
        #expect(reading.outcome == .failed(exitCode: 1))
        #expect(reading.data == Data("==> Fetching something\n".utf8))
        #expect(reading.messages.lines == ["Error: something: it broke"])
        #expect(!reading.isCutShort)
    }

    @Test func readingIsLimitedToo() async {
        let reading = await runner.read(BrewCommand(["many", "50000"]), upTo: 100_000)
        #expect(reading.data.count == 100_000)
        #expect(reading.isCutShort)
        #expect(reading.outcome == .succeeded)
    }

    // MARK: Nothing waits for typed input

    @Test func aQuestionGetsNoAnswerInsteadOfWaiting() async {
        let result = await runner.run(BrewCommand(["asks"]))
        #expect(result.outcome == .failed(exitCode: 1))
        #expect(result.output.lines == ["Do you want to proceed? [y/n] no answer"])
    }

    @Test func thereIsNoTerminalToOpen() async {
        let result = await runner.run(BrewCommand(["asks-terminal"]))
        #expect(result.outcome == .failed(exitCode: 1))
        #expect(result.output.lines == ["Error: a terminal is required to read the password"])
    }

    // MARK: Cancelling

    @Test func cancellingLetsBrewTidyUp() async throws {
        let file = FakeBrew.temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let run = runner.start(BrewCommand(["tidy", file.path]))
        try await run.untilReady()
        run.cancel()
        let result = await run.result()
        #expect(result.outcome == .cancelled)
        #expect(result.output.lines.contains("One sec, cleaning up..."))
        #expect(try String(contentsOf: file, encoding: .utf8) == "tidied\n")
    }

    @Test func cancellingUsesForceWhenIgnored() async throws {
        let run = FakeBrew.runner(politeWait: .milliseconds(300)).start(BrewCommand(["stubborn"]))
        try await run.untilReady()
        let start = ContinuousClock.now
        run.cancel()
        #expect(await run.result().outcome == .cancelled)
        #expect(start.duration(to: .now) >= .milliseconds(600))
    }

    @Test func cancellingStopsEverythingItStarted() async throws {
        let file = FakeBrew.temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let run = FakeBrew.runner(politeWait: .milliseconds(300)).start(BrewCommand(["family", file.path]))
        try await run.untilReady()
        let helpers = try FakeBrew.processes(in: file)
        #expect(helpers.count == 3)
        #expect(helpers.allSatisfy(FakeBrew.isRunning))
        run.cancel()
        #expect(await run.result().outcome == .cancelled)
        // Launchd may need a moment to clear away the ones whose parent is gone.
        try await eventually { !helpers.contains(where: FakeBrew.isRunning) }
    }

    @Test func cancellingAFloodOfOutput() async throws {
        let run = runner.start(BrewCommand(["endless"]))
        try await eventually { run.output.omittedLineCount > 100_000 }
        run.cancel()
        let result = await run.result()
        #expect(result.outcome == .cancelled)
        #expect(result.output.lines.count <= 12_500)
    }

    @Test func cancellingRightAwayAndTwice() async {
        let run = runner.start(BrewCommand(["slow", "600"]))
        run.cancel()
        run.cancel()
        #expect(await run.result().outcome == .cancelled)
    }

    @Test func cancellingTheTaskStopsTheCommand() async throws {
        let task = Task { await runner.run(BrewCommand(["slow", "600"])) }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        #expect(await task.value.outcome == .cancelled)
    }

    @Test func finishingDespiteCancelIsSuccess() async throws {
        let run = runner.start(BrewCommand(["finishes-anyway"]))
        try await run.untilReady()
        run.cancel()
        let result = await run.result()
        #expect(result.outcome == .succeeded)
        #expect(result.output.lines.last == "==> Done")
    }

    @Test(arguments: ["succeed", "fail"]) func cancellingAfterTheEndChangesNothing(mode: String) async {
        let run = runner.start(BrewCommand([mode, "7"]))
        let outcome = await run.result().outcome
        run.cancel()
        #expect(await run.result().outcome == outcome)
        #expect(outcome == (mode == "succeed" ? .succeeded : .failed(exitCode: 7)))
    }

    /// Presses Cancel at slightly different moments around the end. Success may only be reported
    /// with all the work done, and cancelled only without.
    @Test func cancellingJustAsItEnds() async {
        await withTaskGroup(of: BrewResult.self) { group in
            for step in 0..<40 {
                group.addTask {
                    let run = runner.start(BrewCommand(["succeed"]))
                    try? await Task.sleep(for: .milliseconds(step * 2))
                    run.cancel()
                    return await run.result()
                }
            }
            for await result in group {
                let isDone = result.output.lines.last == "==> Done"
                switch result.outcome {
                case .succeeded: #expect(isDone)
                case .cancelled: break
                default: Issue.record("Unexpected \(result.outcome)")
                }
            }
        }
    }

    /// `brew` may leave a helper running on purpose. That shouldn't hold up the result, and the
    /// helper stays alive.
    @Test func doesNotWaitForAHelperLeftBehind() async throws {
        let file = FakeBrew.temporaryFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let start = ContinuousClock.now
        let result = await runner.run(BrewCommand(["leaves", file.path]))
        #expect(result.outcome == .succeeded)
        #expect(result.output.lines == ["==> Done"])
        #expect(start.duration(to: .now) < .seconds(20))

        let helper = try #require(try FakeBrew.processes(in: file).first)
        #expect(FakeBrew.isRunning(helper))
        kill(helper, SIGKILL)
    }

    /// macOS announces the end of a process just before its exit code can be read. Looking too
    /// early once left a command "running" for ever, in about one of a few thousand runs.
    @Test func everyEndIsNoticed() async {
        let runner = BrewRunner(executable: URL(filePath: "/bin/sleep"))
        await withTaskGroup(of: BrewOutcome.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    for _ in 0..<100 where await runner.run(BrewCommand(["0.005"])).outcome != .succeeded {
                        return .cancelled
                    }
                    return .succeeded
                }
            }
            for await outcome in group { #expect(outcome == .succeeded) }
        }
    }

    /// Ended processes stay around as zombies when nobody collects them.
    @Test func leavesNothingBehind() async throws {
        for _ in 0..<5 { _ = await runner.run(BrewCommand(["slow", "1", "0.01"])) }
        #expect(try children(running: "slow 1 0.01").isEmpty)
    }

    private func children(running arguments: String) throws -> [pid_t] {
        let ps = Process()
        let pipe = Pipe()
        ps.executableURL = URL(filePath: "/bin/ps")
        ps.arguments = ["-axo", "pid=,ppid=,command="]
        ps.standardOutput = pipe
        try ps.run()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, pid_t(parts[1]) == getpid(), parts[2].hasSuffix("fake-brew \(arguments)") else { return nil }
            return pid_t(parts[0])
        }
    }
}
