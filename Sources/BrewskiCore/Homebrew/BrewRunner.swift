import Foundation

/// Runs `brew` away from the caller's thread and collects what it prints as it arrives.
///
/// Anything that changes what is installed belongs in `BrewQueue`, which uses this. Use this
/// directly only for commands that just read, such as `info` or `install --dry-run`.
public struct BrewRunner: Hashable, Sendable {
    public let executable: URL
    /// The folder of Homebrew's own is one above the one with its command.
    public var homebrewFolder: String { executable.deletingLastPathComponent().deletingLastPathComponent().path }
    /// How long `brew` gets to tidy up after being asked to stop.
    let politeWait: Duration
    /// How long what is left gets after being told to stop, before it is ended by force.
    let firmWait: Duration

    public init(executable: URL) {
        self.init(executable: executable, politeWait: .seconds(10))
    }

    init(executable: URL, politeWait: Duration, firmWait: Duration = .seconds(2)) {
        self.executable = executable
        self.politeWait = politeWait
        self.firmWait = firmWait
    }

    /// Starts a command. The returned run shows its output while it is busy, and can stop it.
    public func start(_ command: BrewCommand) -> BrewRun {
        BrewRun(runner: self, command: command, dataLimit: nil)
    }

    /// The same for a command that may ask for the admin password. Only for `BrewQueue`: nothing else
    /// is started by someone who is there to give it.
    /// - Parameter onRequest: Called on any thread with what is asked, and with `nil` once it isn't any more.
    func start(
        _ command: BrewCommand, askingWith passwords: PasswordHelper,
        onRequest: @escaping @Sendable (PasswordRequest?) -> Void
    ) -> BrewRun {
        BrewRun(runner: self, command: command, dataLimit: nil, passwords: passwords, onRequest: onRequest)
    }

    /// Runs a command until it ends. Cancelling the task stops the command.
    public func run(_ command: BrewCommand) async -> BrewResult {
        let run = start(command)
        return await withTaskCancellationHandler {
            await run.result()
        } onCancel: {
            run.cancel()
        }
    }

    /// Runs a command whose answer is data, such as JSON, and keeps that apart from warnings.
    /// Cancelling the task stops the command.
    public func read(_ command: BrewCommand, upTo limit: Int = 100_000_000) async -> BrewReading {
        let run = BrewRun(runner: self, command: command, dataLimit: limit)
        let result = await withTaskCancellationHandler {
            await run.result()
        } onCancel: {
            run.cancel()
        }
        let (data, isCutShort) = run.data
        var messages = result.output
        messages.commands = [command.text]
        return BrewReading(outcome: result.outcome, data: data, isCutShort: isCutShort, messages: messages)
    }
}
