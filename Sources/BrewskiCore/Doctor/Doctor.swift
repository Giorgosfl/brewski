import Foundation
import Observation

/// Homebrew's check of itself, `brew doctor`. The app has one, made in `AppDelegate`.
///
/// It only looks. It is in the queue all the same, because halfway through an install Homebrew would find
/// problems that aren't there. As a routine job, so it can't ask for a password and needs no closing.
@MainActor
@Observable
public final class Doctor {
    public enum Activity: Hashable, Sendable {
        /// Something else has to finish first.
        case waiting
        case checking
        case stopping
    }

    /// The last check that ended by itself, with what became of it.
    public struct Result: Sendable {
        public let report: DoctorReport
        public let date: Date
        let executable: URL
    }

    /// Of the Homebrew that is used now. `nil` if that one wasn't checked since Brewski was opened.
    public var result: Result? {
        guard let last, last.executable == homebrew.status?.executable else { return nil }
        return last
    }

    public var activity: Activity? {
        switch job?.state {
        case nil: nil
        case .waiting: .waiting
        case .running, .ended: .checking
        case .stopping: .stopping
        }
    }

    /// Also when Homebrew doesn't work, because that is when it helps most.
    public var canCheck: Bool { job == nil && homebrew.runnerForCheckingItself != nil }

    private var last: Result?
    private var job: BrewJob?
    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let homebrew: HomebrewModel
    @ObservationIgnored private let now: () -> Date

    public convenience init(queue: BrewQueue, homebrew: HomebrewModel) {
        self.init(queue: queue, homebrew: homebrew, now: { Date() })
    }

    init(queue: BrewQueue, homebrew: HomebrewModel, now: @escaping () -> Date) {
        self.queue = queue
        self.homebrew = homebrew
        self.now = now
    }

    public func check() {
        guard canCheck, let runner = homebrew.runnerForCheckingItself else { return }
        let job = queue.add("Check My Homebrew", .doctor, using: runner, isRoutine: true)
        self.job = job
        Task {
            // Nothing is made of half an answer. The last result stays then.
            if let report = DoctorReport(await job.result()) {
                last = Result(report: report, date: now(), executable: runner.executable)
            }
            self.job = nil
        }
    }

    public func stop() {
        if let job { queue.cancel(job) }
    }
}

extension BrewCommand {
    /// Changes nothing. Not with `--json`: that isn't documented, and doesn't say that all is well.
    static let doctor = BrewCommand(["doctor"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
}
