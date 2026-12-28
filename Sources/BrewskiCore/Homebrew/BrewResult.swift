import Foundation

/// How a command ended.
public enum BrewOutcome: Hashable, Sendable {
    case succeeded
    /// It ran and reported a problem. A command that was killed by something other than
    /// Brewski has 128 plus the signal number as its code, as in a terminal.
    case failed(exitCode: Int32)
    /// It was stopped before it was done, or never started because it was still waiting.
    /// If it finished anyway, the outcome is what really happened and not this.
    case cancelled
    /// `brew` couldn't be run at all. The message is the system's reason.
    case couldNotStart(message: String)
}

public struct BrewResult: Sendable {
    public let outcome: BrewOutcome
    public let output: BrewOutput
    /// What it was doing when it was cancelled. Says nothing about any other outcome.
    public let stoppedAt: StoppedAt

    public enum StoppedAt: Hashable, Sendable {
        case anyPoint
        /// It asked for the password, and didn't get one.
        case password
        /// Something ran as administrator. That can't be stopped, so it went on to its end, but
        /// Homebrew wasn't there any more to keep a record of it.
        case administratorStep
    }

    public init(outcome: BrewOutcome, output: BrewOutput, stoppedAt: StoppedAt = .anyPoint) {
        self.outcome = outcome
        self.output = output
        self.stoppedAt = stoppedAt
    }
}

/// The result of a command whose answer is data, such as `info --json=v2`.
public struct BrewReading: Sendable {
    public let outcome: BrewOutcome
    /// Exactly what it wrote to standard output.
    public let data: Data
    /// More was written than Brewski is willing to keep, so `data` is missing its end.
    public let isCutShort: Bool
    /// Warnings and errors, which `brew` writes to standard error.
    public let messages: BrewOutput
}
