import Foundation
import Observation

/// Uninstalls things, in the same steps as `Installer`: find out what would go, have the person
/// confirm exactly that, and only then add it to the queue. The app has one, made in `AppDelegate`.
@MainActor
@Observable
public final class Uninstaller {
    /// The question that is open. There is never more than one.
    public private(set) var check: UninstallCheck?

    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    @ObservationIgnored let openApps: OpenApps
    @ObservationIgnored private var asking: Task<Void, Never>?

    /// - Parameter runner: The Homebrew to use, or `nil` while there is none.
    public init(
        queue: BrewQueue, installed: InstalledStore, openApps: OpenApps = .none,
        runner: @escaping @MainActor () -> BrewRunner?
    ) {
        self.openApps = openApps
        self.queue = queue
        self.installed = installed
        self.runner = runner
    }

    public func state(of id: CatalogItem.ID) -> UninstallState {
        if let activity = ItemActivity(of: id, in: queue, installed) { return .busy(activity) }
        switch installed.state(of: id) {
        case .notInstalled: return .notInstalled
        case .unknown: return .unknown(isChecking: installed.isRefreshing)
        case .installed:
            // After a failed read this is an old answer, and no reason to offer anything.
            if installed.problem != nil { return .unknown(isChecking: installed.isRefreshing) }
            return runner() == nil ? .noHomebrew : .available
        }
    }

    /// Opens the question and starts finding out what would go. Changes nothing.
    public func ask(about id: CatalogItem.ID) {
        guard check == nil, state(of: id) == .available, let item = installed.item(id), let runner = runner()
        else { return }
        check = UninstallCheck(item: item, runner: runner)
        lookIntoIt()
    }

    /// Whether the settings and data of an app go too. Always starts as no.
    public func setDeletesData(_ deletesData: Bool) {
        guard check?.answer?.plan?.canDeleteData == true else { return }
        check?.deletesData = deletesData
    }

    /// After anything that can't be confirmed.
    public func tryAgain() {
        guard let check, let answer = check.answer, answer.plan == nil else { return }
        self.check?.answer = nil
        lookIntoIt()
    }

    /// Closes the question, and stops looking if that was still going on.
    public func cancel() {
        asking?.cancel()
        asking = nil
        check = nil
    }

    /// Only does something when there is a plan to say yes to. Pressing twice does it once.
    public func confirm() {
        guard let check, let plan = check.answer?.plan else { return }
        let item = check.item
        let uses = plan.appUses(of: item.item.displayName)
        guard !openApps.mustQuitFirst(uses) else { return }
        cancel()
        // Something may have changed while the question was open.
        guard state(of: item.id) == .available else { return }
        guard installed.item(item.id)?.versions == item.versions else {
            ask(about: item.id)
            return
        }
        let name = item.item.displayName
        let deletesData = check.deletesData && plan.canDeleteData
        let command = BrewCommand.uninstall(item.id, deletingData: deletesData, dryRun: false)
        let turn = Turn()
        queue.add(
            deletesData ? "Uninstall \(name) and its data" : "Uninstall \(name)",
            command,
            for: item.id,
            using: check.runner,
            retry: BrewJob.Retry(
                isPossible: { [weak self] in self?.state(of: item.id) == .available },
                start: { [weak self] in self?.ask(about: item.id) })
        ) { [self] result in
            await installed.catchUp()
            if turn.isStillOpen { return JobReport(stillOpen: name) }
            // After a failed read the list is still the old one, which proves nothing.
            let contents = installed.problem == nil ? installed.contents : nil
            let versionsLeft = contents.map { $0.item(item.id)?.versions }
            let isGone = versionsLeft == .some(nil)
            // Only once the item is really gone: until then it needs them.
            let extrasFollow = result.outcome == .succeeded && isGone && removeExtras(plan.extras, of: name, check.runner)
            return JobReport(
                uninstalling: name,
                result,
                version: plan.version,
                versionsLeft: versionsLeft,
                deletingData: deletesData,
                hasExtrasLeft: !plan.extras.isEmpty && !extrasFollow
            )
        } decide: { [openApps] in
            // It may have been opened again while this waited.
            turn.isStillOpen = openApps.mustQuitFirst(uses)
            return turn.isStillOpen ? nil : command
        }
    }

    /// What was found out when it was the job's turn.
    private final class Turn {
        var isStillOpen = false
    }

    /// As a job of its own, by name. So nothing goes that wasn't in the question, whatever changed
    /// in the meantime. If something has started to need them, Homebrew refuses.
    /// - Returns: Whether there was anything to remove.
    private func removeExtras(_ extras: [ChangePart], of name: String, _ runner: BrewRunner) -> Bool {
        let there = extras.filter { extra in
            // Not if someone chose it or held it since.
            installed.contents?.item(named: extra.name, kind: .commandLineTool).map { $0.isExtra && !$0.isHeld } == true
        }
        guard !there.isEmpty else { return false }
        queue.add(
            there.count == 1 ? "Uninstall the extra of \(name)" : "Uninstall the extras of \(name)",
            .uninstallExtras(there.map(\.name)),
            using: runner
        ) { [installed] result in
            await installed.catchUp()
            let contents = installed.problem == nil ? installed.contents : nil
            return JobReport(
                uninstallingExtras: there.map(\.displayName),
                result,
                left: contents.map { contents in
                    there.filter { contents.item(named: $0.name, kind: .commandLineTool) != nil }.map(\.displayName)
                }
            )
        }
        return true
    }

    private func lookIntoIt() {
        guard let check else { return }
        asking = Task {
            await queue.routineJobsDone()
            // A job that just ended may have changed what needs what.
            await installed.catchUp()
            guard !Task.isCancelled else { return }
            async let reading = check.runner.read(.uninstall(check.item.id, dryRun: true))
            async let record = check.item.id.kind == .app ? AppRecord.read(for: check.item, using: check.runner) : nil
            let answer = await UninstallAnswer(reading, for: check.item, record: record, installed: installed.contents)
            guard !Task.isCancelled, self.check?.id == check.id else { return }
            openApps.look()
            self.check?.answer = answer
            // The list must be out of date, or there would have been no button.
            if case .failed(_, let words) = answer, BrewProblem(in: words) == .notInstalled { installed.startRefresh() }
        }
    }
}

/// The question whether to uninstall something.
public struct UninstallCheck: Identifiable, Sendable {
    public let id = UUID()
    public let item: InstalledItem
    /// `nil` while it is still being found out.
    public internal(set) var answer: UninstallAnswer?
    /// Also the settings and data. Off every time a question opens.
    public internal(set) var deletesData = false
    /// The Homebrew that was asked is also the one that does it.
    let runner: BrewRunner

    init(item: InstalledItem, runner: BrewRunner) {
        self.item = item
        self.runner = runner
    }
}
