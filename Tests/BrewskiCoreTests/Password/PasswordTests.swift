import Foundation
import Testing

@testable import BrewskiCore

/// From a job that needs the password to `sudo` and back. Homebrew is `scripts/fake-brew`, and `sudo`
/// is `PretendSudo`: the real one is never run.
@MainActor @Suite(.timeLimit(.minutes(1))) struct PasswordTests {
    // MARK: Giving it

    @Test func theRightPasswordArrives() async throws {
        let trial = try PasswordTrial()
        let job = trial.add("administrator")
        try await trial.untilAsked(job)
        let request = try #require(job.passwordRequest)
        #expect(!request.isRetry && request.question == nil)
        #expect(job.state == .running)
        // Others wait.
        let next = trial.add("succeed")
        #expect(next.state == .waiting)
        job.answer(request.id, with: try #require(Secret(trial.password)))
        #expect(job.passwordRequest == nil)
        #expect(await job.result().outcome == .succeeded)
        #expect(await next.result().outcome == .succeeded)
        #expect(try trial.log == ["right"])
        #expect(trial.requests.count == 1)
    }

    @Test(arguments: ["ünï çødé 🔑", " spaces at the ends ", "'\"$(echo no)`\\%s\t", String(repeating: "x", count: 1_023)])
    func oddPasswordsArriveWhole(_ password: String) async throws {
        let trial = try PasswordTrial()
        // What arrives is wrong, so it is compared with what the pretend `sudo` calls right.
        try trial.homebrew.write(sha256(password), to: "sudo-password")
        trial.answers = [password]
        #expect(await trial.add("administrator").result().outcome == .succeeded)
        #expect(try trial.log == ["right"])
    }

    @Test func aWrongOneCanBeTriedAgain() async throws {
        let trial = try PasswordTrial()
        trial.answers = ["not it", trial.password]
        let job = trial.add("administrator")
        #expect(await job.result().outcome == .succeeded)
        #expect(trial.requests.map(\.isRetry) == [false, true])
        #expect(try trial.log == ["wrong", "right"])
    }

    @Test func tooManyWrongOnesEndTheJob() async throws {
        let trial = try PasswordTrial()
        trial.answers = ["one", "two", "three", trial.password]
        // Homebrew tries once more, to put things back. That isn't asked any more.
        let job = trial.add("administrator", "password-revert")
        #expect(await job.result().outcome == .failed(exitCode: 1))
        #expect(trial.requests.map(\.isRetry) == [false, true, true])
        #expect(try trial.log == ["wrong", "wrong", "wrong", "nothing"])
        #expect(BrewProblem(in: job.output, account: .administrator) == .wrongPassword)
    }

    @Test func itIsRememberedWithinAJobButNotAfterIt() async throws {
        let trial = try PasswordTrial()
        trial.answers = [trial.password, trial.password]
        #expect(await trial.add("administrator", "password-twice").result().outcome == .succeeded)
        #expect(try trial.log == ["right", "remembered"])
        #expect(await trial.add("administrator").result().outcome == .succeeded)
        #expect(try trial.log == ["right", "remembered", "right"])
    }

    @Test(arguments: ["password-twice", "password-script"])
    func severalQuestionsInOneJob(_ how: String) async throws {
        let trial = try PasswordTrial(how == "password-twice" ? ["sudo-forgets": ""] : [:])
        trial.answers = [trial.password, trial.password]
        #expect(await trial.add("administrator", how).result().outcome == .succeeded)
        // The second isn't there because the first was wrong.
        #expect(trial.requests.map(\.isRetry) == [false, false])
        #expect(trial.requests.map(\.isAnotherStep) == [false, true])
        #expect(try trial.log == ["right", "right"])
    }

    @Test func nothingIsAskedWhenAFingerIsEnough() async throws {
        let trial = try PasswordTrial(["sudo-touch-id": ""])
        #expect(await trial.add("administrator").result().outcome == .succeeded)
        #expect(trial.requests.isEmpty)
    }

    @Test func anotherQuestionIsPassedOn() async throws {
        let trial = try PasswordTrial(["sudo-question": "Enter PIN for 'card':"])
        trial.answers = [trial.password]
        #expect(await trial.add("administrator").result().outcome == .succeeded)
        #expect(trial.requests.map(\.question) == ["Enter PIN for 'card':"])
    }

    // MARK: Not giving it

    @Test(arguments: ["password", "password-revert", "password-stubborn"])
    func cancelStopsTheWholeJob(_ how: String) async throws {
        let trial = try PasswordTrial()
        let job = trial.add("administrator", how)
        try await trial.untilAsked(job)
        let start = ContinuousClock.now
        trial.queue.cancel(job)
        #expect(job.passwordRequest == nil)
        let result = await job.result()
        #expect(result.stoppedAt == .password)
        #expect(result.outcome == .cancelled)
        // By itself, and not because it was ended by force after 10 seconds.
        #expect(start.duration(to: .now) < .seconds(9))
        #expect(trial.requests.count == 1)
    }

    @Test func anAnswerThatComesTooLateGoesNowhere() async throws {
        let trial = try PasswordTrial()
        let job = trial.add("administrator")
        try await trial.untilAsked(job)
        let request = try #require(job.passwordRequest)
        let late = try #require(Secret(trial.password))
        trial.queue.cancel(job)
        job.answer(request.id, with: late)
        #expect(late.isWiped)
        #expect(await job.result().outcome == .cancelled)
        #expect(try trial.log == ["nothing"])
    }

    @Test(arguments: ["job", "helper"])
    func theBoxClosesWhenItDies(_ which: String) async throws {
        let trial = try PasswordTrial()
        let job = trial.addScript(#"echo $$ >"$(dirname "$1")/pid"; "$1" -A -E -- /usr/bin/true; echo after"#)
        try await trial.untilAsked(job)
        let script = try #require(try FakeBrew.processes(in: trial.bin.appending(path: "pid")).first)
        let sudo = try #require(children(of: script, named: "PretendSudo").first)
        kill(which == "job" ? script : try #require(children(of: sudo, named: "BrewskiAsk").first), SIGKILL)
        try await eventually { job.passwordRequest == nil }
        let result = await job.result()
        #expect(result.stoppedAt == .anyPoint)
        #expect(result.output.text.contains("after") == (which == "helper"))
        // Once the job is gone, `sudo` may or may not get to say that it got nothing. It never gets more.
        let log = try trial.log
        #expect(log == ["nothing"] || (which == "job" && log.isEmpty))
    }

    @Test func thePasswordIsNotHandedOverOnceSudoIsGone() async throws {
        let trial = try PasswordTrial()
        let job = trial.addScript(#""$1" -A -E -- /usr/bin/true & echo $! >"$(dirname "$1")/pid"; wait $!; sleep 0.5"#)
        try await trial.untilAsked(job)
        let pid = trial.bin.appending(path: "pid")
        try await eventually { try FileManager.default.fileExists(atPath: pid.path) && !FakeBrew.processes(in: pid).isEmpty }
        kill(try #require(try FakeBrew.processes(in: pid).first), SIGKILL)
        let secret = try #require(Secret(trial.password))
        try await Task.sleep(for: .milliseconds(50))
        job.answer(try #require(job.passwordRequest).id, with: secret)
        _ = await job.result()
        // That happens where the job is watched, not here.
        try await eventually { secret.isWiped }
        #expect(try trial.log.isEmpty)
        #expect(!job.output.text.contains(trial.password))
    }

    @Test func quittingWhileTheBoxIsOpen() async throws {
        let trial = try PasswordTrial()
        let job = trial.add("administrator", "password-stubborn")
        try await trial.untilAsked(job)
        await trial.queue.close()
        #expect(job.passwordRequest == nil)
        #expect(job.outcome != nil)
    }

    // MARK: What can't be stopped

    @Test func aStepAsAdministratorIsWaitedFor() async throws {
        let trial = try PasswordTrial()
        trial.answers = [trial.password]
        let job = trial.addScript(Self.stepUntilGo)
        let next = trial.add("succeed")
        try await eventually { try trial.log == ["right"] }
        trial.queue.cancel(job)
        try await eventually { job.isWaitingForAdministrator }
        #expect(job.state == .stopping)
        #expect(next.state == .waiting)
        try trial.homebrew.write("", to: "go")
        let result = await job.result()
        #expect(result.outcome == .cancelled)
        #expect(result.stoppedAt == .administratorStep)
        #expect(!job.isWaitingForAdministrator)
        #expect(await next.result().outcome == .succeeded)
    }

    @Test func quittingDoesNotWaitForIt() async throws {
        let trial = try PasswordTrial()
        trial.answers = [trial.password]
        let job = trial.addScript(Self.stepUntilGo)
        try await eventually { try trial.log == ["right"] }
        // This only comes back if it leaves the step alone, because that isn't done before `go`.
        await trial.queue.close()
        #expect(job.outcome == .cancelled)
        try trial.homebrew.write("", to: "go")
    }

    /// Something as administrator, that goes on until there is a file called `go`.
    private static let stepUntilGo =
        #""$1" -A -E -- /bin/bash -c 'until [[ -e "$0" || ! -d "${0%/*}" ]]; do sleep 0.02; done' "$(dirname "$1")/go""#

    // MARK: Who gets asked

    @Test func onlyJobsThatSomeoneStarted() async throws {
        let trial = try PasswordTrial()
        let routine = trial.add("administrator", isRoutine: true)
        #expect(await routine.result().outcome == .failed(exitCode: 1))
        #expect(routine.output.text.contains("a terminal is required"))

        let command = BrewCommand(["administrator"], environment: ["SUDO_ASKPASS": PasswordTrial.program("BrewskiAsk").path])
        #expect(await trial.homebrew.runner.run(command).outcome == .failed(exitCode: 1))
        #expect(await trial.homebrew.runner.read(command).outcome == .failed(exitCode: 1))
        #expect(trial.requests.isEmpty)
        #expect(try trial.log == ["no way to ask", "no way to ask", "no way to ask"])
    }

    @Test func aStandardAccountIsNotAsked() async throws {
        let trial = try PasswordTrial(account: .standard)
        let job = trial.add("administrator")
        #expect(await job.result().outcome == .failed(exitCode: 1))
        #expect(trial.requests.isEmpty)
        #expect(BrewProblem(in: job.output, account: .standard) == .needsAdministrator)
        #expect(BrewProblem(in: job.output, account: .administrator) == .needsPassword)
    }

    private func children(of parent: pid_t, named name: String) -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: 8_192)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        return pids.prefix(count).filter { pid in
            ProcessDetails(of: pid)?.parent == parent && ProcessDetails.program(of: pid)?.hasSuffix("/" + name) == true
        }
    }
}
