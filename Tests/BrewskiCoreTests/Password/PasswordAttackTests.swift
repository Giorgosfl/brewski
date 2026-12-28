import Foundation
import Testing

@testable import BrewskiCore

/// Everything else on this Mac that would like the box, or what is typed in it. All of these run as the
/// same user as the app, so files that only this user can read don't stop them.
@MainActor @Suite(.timeLimit(.minutes(1))) struct PasswordAttackTests {
    /// A job that says where its helper is, and asks for the password once there is a file called `go`.
    private struct Target {
        let trial: PasswordTrial
        let job: BrewJob
        /// What the job has in SUDO_ASKPASS.
        let ask: URL
        var folder: URL { ask.deletingLastPathComponent() }

        func letItAsk() throws { try trial.homebrew.write("", to: "go") }
    }

    private func target(then line: String = #""$1" -A -E -- /usr/bin/true"#) async throws -> Target {
        let trial = try PasswordTrial()
        let job = trial.addScript(#"echo "ask=$SUDO_ASKPASS"; until [[ -e "$(dirname "$1")/go" ]]; do sleep 0.02; done; "# + line)
        var path: Substring?
        try await eventually {
            path = job.output.text.split(separator: "\n").first { $0.hasPrefix("ask=") }?.dropFirst(4)
            return path != nil
        }
        return Target(trial: trial, job: job, ask: URL(filePath: String(try #require(path))))
    }

    /// The job still works afterwards, and there was only its own box.
    private func finish(_ target: Target) async throws {
        try target.letItAsk()
        try await target.trial.untilAsked(target.job)
        #expect(target.trial.requests.count == 1)
        target.job.answer(try #require(target.job.passwordRequest).id, with: try #require(Secret(target.trial.password)))
        #expect(try await end(of: target.job).outcome == .succeeded)
        #expect(try target.trial.log == ["right"])
        #expect(!FileManager.default.fileExists(atPath: target.folder.path))
    }

    /// With a limit, because a box that shouldn't be there would stay open.
    private func end(of job: BrewJob) async throws -> BrewResult {
        try await eventually(within: .seconds(5)) { job.outcome != nil }
        return await job.result()
    }

    @Test func theFolderIsOnlyForThisUser() async throws {
        let target = try await target()
        func rights(_ file: URL) throws -> Int {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            return try #require(attributes[.posixPermissions] as? Int)
        }
        #expect(try rights(target.folder) == 0o700)
        #expect(try rights(target.folder.appending(path: "key")) == 0o600)
        #expect(try rights(target.folder.appending(path: "socket")) == 0o600)
        try await finish(target)
    }

    @Test func anotherProgramWithTheRightKey() async throws {
        let target = try await target()
        let key = try Data(contentsOf: target.folder.appending(path: "key"))
        let visitor = try #require(Visitor(target.folder.appending(path: "socket")))
        #expect(visitor.ask("Password:", key: key) == nil)
        #expect(target.job.passwordRequest == nil)
        try await finish(target)
    }

    /// Also while the box is open, which is when there is something to get.
    @Test func aSecondConnectionWhileTheBoxIsOpen() async throws {
        let target = try await target()
        let key = try Data(contentsOf: target.folder.appending(path: "key"))
        try target.letItAsk()
        try await target.trial.untilAsked(target.job)
        let request = target.job.passwordRequest
        let visitor = try #require(Visitor(target.folder.appending(path: "socket")))
        #expect(visitor.ask("Password:", key: key) == nil)
        let (code, said) = try await PasswordTrial.run(target.ask, ["Password:"])
        #expect(code == 1 && said.isEmpty)
        #expect(target.job.passwordRequest == request)
        try await finish(target)
    }

    @Test func theHelperRunByHand() async throws {
        let target = try await target()
        // The one of the job, and the one in the app.
        for program in [target.ask, PasswordTrial.program("BrewskiAsk")] {
            let (code, said) = try await PasswordTrial.run(program, ["Password:"])
            #expect(code == 1 && said.isEmpty)
        }
        #expect(target.trial.requests.isEmpty)
        try await finish(target)
    }

    /// With `sudo` in between, but one that the job has nothing to do with.
    @Test func sudoOutsideOfTheJob() async throws {
        let target = try await target()
        let other = try PasswordTrial()
        let sudo = other.bin.appending(path: "sudo")
        let (code, _) = try await PasswordTrial.run(
            sudo, ["-A", "-E", "--", "/usr/bin/true"], environment: ["SUDO_ASKPASS": target.ask.path])
        #expect(code == 1)
        #expect(try other.log == ["nothing"])
        #expect(target.trial.requests.isEmpty)
        try await finish(target)
    }

    /// Two jobs at once don't happen in the app, but the password of one is not for the other.
    @Test func anotherJob() async throws {
        let target = try await target()
        let other = try PasswordTrial()
        let job = other.addScript(#"SUDO_ASKPASS="\#(target.ask.path)" "$1" -A -E -- /usr/bin/true"#)
        #expect(try await end(of: job).output.text.contains("ended with 1"))
        #expect(target.trial.requests.isEmpty && other.requests.isEmpty)
        try await finish(target)
    }

    /// Something in the job runs the helper itself, and would get to read what it prints.
    @Test func theJobWithoutSudo() async throws {
        let target = try await target(then: #"echo "got <$("$SUDO_ASKPASS" Password:)>"; "$1" -A -E -- /usr/bin/true"#)
        try await finish(target)
        #expect(target.job.output.text.contains("got <>"))
    }

    @Test func aWrongKey() async throws {
        let target = try await target()
        try Data(repeating: 7, count: 32).write(to: target.folder.appending(path: "key"))
        try target.letItAsk()
        _ = try await end(of: target.job)
        #expect(target.trial.requests.isEmpty)
        #expect(try target.trial.log == ["nothing"])
    }

    /// The same program, but signed by someone else, in the place of ours.
    @Test func anotherHelper() async throws {
        let target = try await target()
        let copy = target.trial.homebrew.folder.appending(path: "BrewskiAsk")
        try FileManager.default.copyItem(at: PasswordTrial.program("BrewskiAsk"), to: copy)
        let (code, _) = try await PasswordTrial.run(
            URL(filePath: "/usr/bin/codesign"), ["--force", "--sign", "-", "--identifier", "someone.else", copy.path])
        #expect(code == 0)
        try FileManager.default.removeItem(at: target.ask)
        try FileManager.default.createSymbolicLink(at: target.ask, withDestinationURL: copy)
        try target.letItAsk()
        _ = try await end(of: target.job)
        #expect(target.trial.requests.isEmpty)
        #expect(try target.trial.log == ["nothing"])
    }

    @Test func aConnectionAfterTheEnd() async throws {
        let target = try await target()
        let kept = target.trial.homebrew.folder.appending(path: "s")
        // Another name for the same socket, so it is still there when the folder is gone.
        try FileManager.default.linkItem(at: target.folder.appending(path: "socket"), to: kept)
        try await finish(target)
        #expect(Visitor(target.folder.appending(path: "socket")) == nil)
        #expect(Visitor(kept) == nil)
        #expect(!FileManager.default.fileExists(atPath: target.ask.path))
    }

    @Test func aFloodDoesNotKeepOursOut() async throws {
        let target = try await target()
        let socket = target.folder.appending(path: "socket")
        let visitors = (0..<200).compactMap { _ in Visitor(socket) }
        try await finish(target)
        withExtendedLifetime(visitors) {}
    }

    /// A second one at the same time gets nothing, and doesn't change the box.
    @Test func twoQuestionsAtOnce() async throws {
        let target = try await target(then: #""$1" -A -E -- /usr/bin/true & "$1" -A -E -- /usr/bin/true & wait"#)
        try target.letItAsk()
        try await target.trial.untilAsked(target.job)
        try await eventually { try target.trial.log == ["nothing"] }
        #expect(target.trial.requests.count == 1)
        target.job.answer(try #require(target.job.passwordRequest).id, with: try #require(Secret(target.trial.password)))
        _ = try await end(of: target.job)
        #expect(try target.trial.log == ["nothing", "right"])
        #expect(target.trial.requests.count == 1)
    }

    /// Neither the box nor anything else tells what was typed.
    @Test func thePasswordIsNowhere() async throws {
        let trial = try PasswordTrial()
        let wrong = "wrong-\(UUID().uuidString)"
        // As administrator, it waits until it was looked at.
        let job = trial.addScript(
            #""$1" -A -E -- /bin/bash -c 'until [[ -e "$0" ]]; do sleep 0.02; done' "$(dirname "$1")/go""#)

        // Every process of this user, with its arguments and environment.
        func look() async throws -> String {
            let (_, processes) = try await PasswordTrial.run(URL(filePath: "/bin/ps"), ["-axwwE", "-o", "pid,command"])
            #expect(!processes.contains(trial.password) && !processes.contains(wrong))
            return processes
        }
        for answer in [wrong, trial.password] {
            try await eventually { job.passwordRequest?.isRetry == (answer != wrong) }
            #expect(try await look().contains("SUDO_ASKPASS=/"))
            job.answer(try #require(job.passwordRequest).id, with: try #require(Secret(answer)))
            // While it is on its way.
            _ = try await look()
        }
        try await eventually { try trial.log == ["wrong", "right"] }
        #expect(try await look().contains(trial.bin.path))
        try trial.homebrew.write("", to: "go")
        #expect(try await end(of: job).outcome == .succeeded)

        var everything = ""
        dump(job, to: &everything)
        dump(try await end(of: job), to: &everything)
        dump(trial.requests, to: &everything)
        everything += job.output.text + "\(String(describing: BrewProblem(in: job.output)))"
        #expect(!everything.contains(trial.password) && !everything.contains(wrong))

        // Files that changed, and the system log. First with something to find, or this proves nothing.
        let places = [trial.homebrew.folder.path, FileManager.default.temporaryDirectory.path]
        let canary = trial.homebrew.folder.appending(path: "canary")
        try Data(trial.password.utf8).write(to: canary)
        #expect(try await find(trial.password, in: [trial.homebrew.folder.path]) == 1)
        try FileManager.default.removeItem(at: canary)
        #expect(try await find(trial.password, in: places) == 0)
    }

    private func find(_ password: String, in places: [String]) async throws -> Int32 {
        let process = Process()
        let input = Pipe()
        process.executableURL = FakeBrew.executable.deletingLastPathComponent().appending(path: "find-password")
        process.arguments = ["10"] + places
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        try input.fileHandleForWriting.write(contentsOf: Data((password + "\n").utf8))
        try input.fileHandleForWriting.close()
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }
}

/// Talks to the app as another program would.
private final class Visitor {
    private let connection: Int32

    /// `nil` if nobody answers.
    init?(_ socketFile: URL) {
        connection = socket(AF_UNIX, SOCK_STREAM, 0)
        var on: Int32 = 1
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var patience = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(socketFile.path.utf8).prefix(103)) }
        let isConnected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(connection, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
            }
        }
        if !isConnected { return nil }
    }

    deinit { close(connection) }

    /// What it gets for an answer, or `nil` if it is disconnected without one. Nothing if it is left waiting.
    func ask(_ question: String, key: Data) -> Data? {
        let message = key + [0, UInt8(question.utf8.count)] + Data(question.utf8)
        _ = message.withUnsafeBytes { write(connection, $0.baseAddress, $0.count) }
        var answer = [UInt8](repeating: 0, count: 2_000)
        let count = read(connection, &answer, answer.count)
        if count == -1, errno == EAGAIN { return Data() }
        return count > 0 ? Data(answer[..<count]) : nil
    }
}
