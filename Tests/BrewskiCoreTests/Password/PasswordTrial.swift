import CryptoKit
import Foundation

@testable import BrewskiCore

/// A pretend Homebrew that asks for a password that was made up on the spot, and someone who answers.
@MainActor final class PasswordTrial {
    let homebrew: FakeHomebrew
    let queue: BrewQueue
    let password = "made-up-\(UUID().uuidString)"
    /// Everything that was asked, in order.
    private(set) var requests: [PasswordRequest] = []
    /// What to say next. With nothing left, the box stays open.
    var answers: [String] = []

    deinit {
        // A test that failed halfway may leave a job behind.
        let queue = queue
        Task { @MainActor in await queue.close() }
    }

    var bin: URL { homebrew.folder.appending(path: "bin") }

    init(_ files: [String: String] = [:], account: Account = .administrator, politeWait: Duration = .seconds(10)) throws {
        homebrew = try FakeHomebrew(files)
        let sudo = homebrew.folder.appending(path: "bin/sudo")
        try FileManager.default.createSymbolicLink(at: sudo, withDestinationURL: Self.program("PretendSudo"))
        queue = BrewQueue(
            passwords: PasswordHelper(program: Self.program("BrewskiAsk"), sudo: SudoProgram(pretend: sudo)),
            account: { account }, updateInterval: .milliseconds(10))
        try homebrew.write(SHA256.hash(data: Data(password.utf8)).map { String(format: "%02x", $0) }.joined(), to: "sudo-password")
        try homebrew.write("", to: "sudo-log")
        queue.whenPasswordRequestChanges { [weak self] job in
            guard let self, let request = job.passwordRequest else { return }
            requests.append(request)
            if !answers.isEmpty, let secret = Secret(answers.removeFirst()) { job.answer(request.id, with: secret) }
        }
    }

    /// Something in the queue that does things as administrator, or anything else `scripts/fake-brew` can do.
    func add(_ arguments: String..., isRoutine: Bool = false) -> BrewJob {
        queue.add("Trial", BrewCommand(arguments), using: homebrew.runner, isRoutine: isRoutine)
    }

    /// Runs a line of shell as part of the job, as an installer script could.
    func addScript(_ line: String) -> BrewJob {
        add("runs", "/bin/bash", "-c", line, "script", bin.appending(path: "sudo").path)
    }

    /// What happened, according to the pretend `sudo`.
    var log: [String] {
        get throws {
            try String(contentsOf: bin.appending(path: "sudo-log"), encoding: .utf8).split(separator: "\n").map(String.init)
        }
    }

    /// Waits until the box is open, and gives the program that `sudo` was told to ask.
    func untilAsked(_ job: BrewJob) async throws {
        try await eventually { job.passwordRequest != nil }
    }

    /// The programs that were built along with the tests.
    static func program(_ name: String) -> URL {
        var image = Dl_info()
        dladdr(#dsohandle, &image)
        var folder = URL(filePath: String(cString: image.dli_fname)).deletingLastPathComponent()
        while folder.path != "/", !FileManager.default.isExecutableFile(atPath: folder.appending(path: name).path) {
            folder.deleteLastPathComponent()
        }
        return folder.appending(path: name)
    }

    /// Runs a program outside of any job, and gives its exit code and what it printed. Ends it if it takes too long.
    static func run(_ program: URL, _ arguments: [String], environment: [String: String] = [:]) async throws -> (Int32, String) {
        let process = Process()
        let output = Pipe()
        process.executableURL = program
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let limit = Task {
            try await Task.sleep(for: .seconds(5))
            kill(process.processIdentifier, SIGKILL)
        }
        defer { limit.cancel() }
        // It can be more than fits in the pipe, so read while it runs, and not where the tests run.
        let said = await Task.detached { output.fileHandleForReading.readDataToEndOfFile() }.value
        while process.isRunning { try await Task.sleep(for: .milliseconds(2)) }
        return (process.terminationStatus, String(decoding: said, as: UTF8.self))
    }
}

func sha256(_ text: String) -> String {
    SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
}
