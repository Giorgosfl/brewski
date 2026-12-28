import Foundation
import Observation

/// Cleans up what Homebrew left behind: tools nothing needs any more, and old versions and downloads.
/// Those are two things, each with its own preview, question and job. The app has one, made in
/// `AppDelegate`.
///
/// Homebrew can't be told exactly which files to remove: it works that out again by itself. So right
/// before it starts, at its turn in the queue, there is a new preview. If that goes further than what
/// was confirmed, nothing happens and the new one is shown. Tools go by name, so there it is exact.
@MainActor
@Observable
public final class Cleaner {
    /// The last preview of each. Stays while there is a new look.
    public private(set) var answers: [CleanupKind: CleanupAnswer] = [:]
    public private(set) var isLooking = false
    /// The question that is open. There is never more than one.
    public private(set) var check: CleanupCheck?
    /// What became of the last time each was cleaned up.
    public private(set) var results: [CleanupKind: CleanupResult] = [:]

    private var jobs: [CleanupKind: BrewJob] = [:]
    /// Whether someone is looking at it. Previews are only made then.
    @ObservationIgnored private var isShown = false
    @ObservationIgnored private var looking: Task<Void, Never>?
    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?

    /// - Parameter runner: The Homebrew to use, or `nil` while there is none.
    public init(queue: BrewQueue, installed: InstalledStore, runner: @escaping @MainActor () -> BrewRunner?) {
        self.queue = queue
        self.installed = installed
        self.runner = runner
        // Whatever it was, it may have left something behind or taken something away.
        queue.whenJobEnds { [weak self] _ in
            guard let self, isShown else { return }
            look()
        }
    }

    // MARK: Looking

    /// For when it comes on screen, and when Homebrew is found while it is.
    public func appear() {
        isShown = true
        look()
    }

    public func disappear() {
        isShown = false
        cancel()
    }

    /// Makes new previews of both. Changes nothing.
    public func look() {
        looking?.cancel()
        guard let runner = runner() else {
            isLooking = false
            return
        }
        isLooking = true
        looking = Task {
            await queue.routineJobsDone()
            await installed.catchUp()
            guard !Task.isCancelled else { return }
            let contents = installed.contents
            async let tools = CleanupAnswer.look(.tools, runner, installed: contents)
            async let files = CleanupAnswer.look(.files, runner, installed: contents)
            let new = await [CleanupKind.tools: tools, .files: files]
            guard !Task.isCancelled else { return }
            answers = new
            isLooking = false
        }
    }

    public func state(of kind: CleanupKind) -> CleanupState {
        if let activity = activity(of: kind) { return .busy(activity) }
        guard runner() != nil else { return .noHomebrew }
        if isLooking { return .looking }
        switch answers[kind] {
        case .plan(let plan, _, _): return plan.isEmpty ? .nothing : .available
        case .unclear: return .unclear
        case .failed: return .failed
        case nil: return .looking
        }
    }

    /// Why there is no preview, if so.
    public func trouble(of kind: CleanupKind) -> Trouble? {
        if case .failed(let report, let words) = answers[kind] { Trouble(report, words) } else { nil }
    }

    private func activity(of kind: CleanupKind) -> ItemActivity? {
        guard let job = jobs[kind] else { return nil }
        return switch job.state {
        case .waiting: .waiting
        case .running: .working
        case .stopping: .stopping
        case .ended: job.isReportComing ? .finishing : nil
        }
    }

    // MARK: Cleaning up

    /// Opens the question, about exactly what is on screen.
    public func ask(_ kind: CleanupKind) {
        guard check == nil, state(of: kind) == .available, let answer = answers[kind], let plan = answer.plan,
              let runner = runner() else { return }
        check = CleanupCheck(plan: plan, answer: answer, hasChanged: false, runner: runner)
    }

    public func cancel() { check = nil }

    /// Pressing twice does it once.
    public func confirm() {
        guard let check, activity(of: check.plan.kind) == nil else { return }
        cancel()
        let confirmed = check.plan
        let kind = confirmed.kind
        results[kind] = nil

        let turn = Turn()
        let title = switch kind {
        case .tools: "Uninstall \(confirmed.count) nothing needs"
        case .files: "Clean up old versions and downloads"
        }
        jobs[kind] = queue.add(
            title, command(for: confirmed), using: check.runner
        ) { [self] result in
            var outcome = await outcome(of: confirmed, turn, result)
            outcome.words = turn.words ?? result.output.after(command(for: turn.plan ?? confirmed))
            results[kind] = outcome
            return outcome.report
        } decide: { [self] in
            await decide(confirmed, turn, check.runner)
        }
    }

    public func clearResult(of kind: CleanupKind) { results[kind] = nil }

    private func command(for plan: CleanupPlan) -> BrewCommand {
        switch plan.kind {
        case .tools: .uninstallExtras(plan.leftovers.map(\.id))
        case .files: .cleanUp(dryRun: false)
        }
    }

    /// What was found out when it was the job's turn.
    private final class Turn {
        /// What is going to go: what was confirmed, without what had disappeared by then.
        var plan: CleanupPlan?
        var stop: CleanupStop?
        /// What Homebrew said when that was because of a failure.
        var words: BrewOutput?
    }

    /// The last look before anything goes.
    private func decide(_ confirmed: CleanupPlan, _ turn: Turn, _ runner: BrewRunner) async -> BrewCommand? {
        // The job before this one may have changed something.
        await installed.catchUp()
        guard !Task.isCancelled else { return nil }
        let answer = await CleanupAnswer.look(confirmed.kind, runner, installed: installed.contents)
        guard !Task.isCancelled else { return nil }
        answers[confirmed.kind] = answer
        switch answer {
        case .unclear(let words): (turn.stop, turn.words) = (.unclear, words)
        case .failed(let report, let words): (turn.stop, turn.words) = (.failed(report), words)
        case .plan(let plan, _, _) where plan.isEmpty: turn.stop = .nothingLeft
        case .plan(let plan, _, _) where plan.goesFurther(than: confirmed):
            turn.stop = .changed
            // Someone who went elsewhere gets no question out of nowhere. The report says where to look.
            if isShown, check == nil { check = CleanupCheck(plan: plan, answer: answer, hasChanged: true, runner: runner) }
        case .plan(let plan, _, _):
            turn.plan = plan
            return command(for: plan)
        }
        return nil
    }

    private func outcome(of confirmed: CleanupPlan, _ turn: Turn, _ result: BrewResult) async -> CleanupResult {
        if let stop = turn.stop { return CleanupResult(confirmed.kind, notStarted: stop) }
        let plan = turn.plan ?? confirmed
        switch plan.kind {
        case .files: return await .afterRemoving(plan, result)
        case .tools:
            await installed.catchUp()
            // After a failed read the list is still the old one, which proves nothing.
            return CleanupResult(
                uninstalling: plan, result, contents: installed.problem == nil ? installed.contents : nil)
        }
    }
}

/// What to show for one of the two things that can be cleaned up.
public enum CleanupState: Hashable, Sendable {
    /// The only state with a button that works.
    case available
    case nothing
    case looking
    case busy(ItemActivity)
    /// Homebrew said something Brewski doesn't understand. See `Cleaner.answers` for this and the next.
    case unclear
    case failed
    case noHomebrew
}

/// The question whether to clean up.
public struct CleanupCheck: Identifiable, Sendable {
    public let id = UUID()
    public let plan: CleanupPlan
    let answer: CleanupAnswer
    /// Someone said yes before, but by then this was more.
    public let hasChanged: Bool
    /// The Homebrew that was asked is also the one that does it.
    let runner: BrewRunner

    public var words: BrewOutput { if case .plan(_, let words, _) = answer { words } else { BrewOutput() } }
    public var warnings: BrewOutput { if case .plan(_, _, let warnings) = answer { warnings } else { BrewOutput() } }
}
