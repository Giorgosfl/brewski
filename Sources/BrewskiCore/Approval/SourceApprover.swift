import Foundation
import Observation

/// Approves one thing from an unofficial source, or takes that back. The app has one, made in `AppDelegate`.
///
/// Homebrew loads nothing from such a source until someone approves it, because from then on it runs
/// code from it. So this always is a question of its own, which shows where the source really is. It is
/// never a part of installing or updating something: that is asked again afterwards.
@MainActor
@Observable
public final class SourceApprover {
    /// The question that is open. There is never more than one.
    public private(set) var check: SourceCheck?

    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private var approving: BrewJob?
    /// What someone was doing when it turned out that this was needed first.
    @ObservationIgnored private var goOn: (@MainActor () -> Void)?

    /// - Parameter runner: The Homebrew to use, or `nil` while there is none.
    public init(queue: BrewQueue, installed: InstalledStore, runner: @escaping @MainActor () -> BrewRunner?) {
        self.queue = queue
        self.installed = installed
        self.runner = runner
    }

    // MARK: Approving

    /// Opens the question and looks up who is behind the source. Approves nothing.
    /// - Parameter goOn: Called once it is approved, if the question is still open then. For showing the
    ///   question about what someone wanted to do again, never for doing it.
    public func ask(about item: UnofficialItem, thenGoOn goOn: (@MainActor () -> Void)? = nil) {
        guard check == nil, let runner = runner() else { return }
        check = SourceCheck(item: item, runner: runner)
        self.goOn = goOn
        lookIntoIt()
    }

    /// After a failure.
    public func tryAgain() {
        guard let check, let answer = check.answer, answer.source == nil else { return }
        self.check?.answer = nil
        lookIntoIt()
    }

    /// Closes the question. Also stops approving, if that hasn't happened yet.
    public func cancel() {
        asking?.cancel()
        asking = nil
        if let approving { queue.cancel(approving) }
        approving = nil
        goOn = nil
        check = nil
    }

    /// Only does something when it is clear what the source is. Pressing twice does it once.
    public func approve() {
        guard let check, !check.isApproving, let source = check.answer?.source, source.isHere else { return }
        self.check?.isApproving = true
        self.check?.hasChanged = false
        let item = check.item
        let turn = Turn()
        approving = queue.add(
            "Approve \(item.fullName)", .approve(item), for: item.id, using: check.runner
        ) { [self] result in
            await installed.catchUp()
            let approval = await Approvals.read(for: [item], using: check.runner)[item]
            let report = JobReport(approving: item, result, approval, hasChanged: turn.source != nil)
            end(check.id, turn, report, result.output, isApproved: approval == .item || approval == .wholeSource)
            return report
        } decide: {
            // It may have waited for a while. What is approved has to be what was on screen.
            let now = await SourceDetails.read([item.source], using: check.runner)?.first
            guard now != source else { return .approve(item) }
            turn.source = now
            turn.isUnknown = now == nil
            return nil
        }
    }

    /// What was found out when it was the job's turn.
    private final class Turn {
        /// The source as it is now, if that isn't what was on screen any more.
        var source: SourceDetails?
        var isUnknown = false
    }

    private func end(_ id: SourceCheck.ID, _ turn: Turn, _ report: JobReport, _ output: BrewOutput, isApproved: Bool) {
        guard check?.id == id else { return }
        approving = nil
        check?.isApproving = false
        if let source = turn.source {
            check?.answer = .source(source)
            check?.hasChanged = true
        } else if isApproved {
            let goOn = goOn
            self.goOn = nil
            check = nil
            goOn?()
        } else {
            check?.answer = .failed(turn.isUnknown ? SourceCheck.unknown : report, output)
        }
    }

    private func lookIntoIt() {
        guard let check else { return }
        asking = Task {
            await queue.routineJobsDone()
            guard !Task.isCancelled else { return }
            let source = await SourceDetails.read([check.item.source], using: check.runner)?.first
            guard !Task.isCancelled, self.check?.id == check.id else { return }
            self.check?.answer = source.map(SourceCheck.Answer.source) ?? .failed(SourceCheck.unknown, BrewOutput())
        }
    }

    // MARK: Withdrawing

    /// Whether the approval of something installed can be taken back here.
    public func canWithdraw(_ source: ItemSource) -> Bool {
        (source.approval == .item || source.approval == .wholeSource) && runner() != nil
            && ItemActivity(of: source.item.id, in: queue, installed) == nil
    }

    /// Takes an approval back. That makes this Mac safer and can be undone, so there is no question.
    public func withdraw(_ source: ItemSource) {
        guard canWithdraw(source) else { return }
        withdraw(source.item, isWholeSource: source.approval == .wholeSource)
    }

    /// For right after approving something that isn't installed yet.
    public func withdraw(_ item: UnofficialItem) {
        withdraw(item, isWholeSource: false)
    }

    private func withdraw(_ item: UnofficialItem, isWholeSource: Bool) {
        guard let runner = runner() else { return }
        let name = isWholeSource ? item.source.text : item.fullName
        queue.add(
            "Withdraw approval of \(name)",
            isWholeSource ? .withdrawApproval(of: item.source) : .withdrawApproval(of: item),
            for: item.id,
            using: runner
        ) { [installed] result in
            await installed.catchUp()
            let approval = await Approvals.read(for: [item], using: runner)[item]
            return JobReport(withdrawing: name, result, approval)
        }
    }
}

/// The question whether to approve something from an unofficial source.
public struct SourceCheck: Identifiable, Sendable {
    public let id = UUID()
    /// What would be approved: exactly this name.
    public let item: UnofficialItem
    /// `nil` while it is still being looked up.
    public internal(set) var answer: Answer?
    /// Someone said yes, and it is being done or waits for its turn.
    public internal(set) var isApproving = false
    /// Someone said yes, but by then the source wasn't the same any more. Nothing was approved.
    public internal(set) var hasChanged = false
    /// The Homebrew that was asked is also the one that does it.
    let runner: BrewRunner

    public enum Answer: Sendable {
        case source(SourceDetails)
        case failed(JobReport, BrewOutput)

        public var source: SourceDetails? { if case .source(let source) = self { source } else { nil } }
    }

    init(item: UnofficialItem, runner: BrewRunner) {
        self.item = item
        self.runner = runner
    }

    static let unknown = JobReport(
        "Brewski couldn't find out where this source comes from. Without that nobody can tell whether to trust it, "
            + "so it can't be approved now.")
}
