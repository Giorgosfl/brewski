import Foundation
import Observation

/// Updates things, in the same steps as `Installer`: find out what would change, have the person
/// confirm exactly that, and only then add it to the queue. Also holds things at their version.
/// The app has one, made in `AppDelegate`.
///
/// Every item gets a job of its own, also when updating all of them. So each has its own result, one
/// that fails doesn't affect the others, and stopping halfway leaves the rest as it was.
@MainActor
@Observable
public final class Updater {
    /// The question that is open. There is never more than one.
    public private(set) var check: UpdateCheck?
    /// What became of the last updates, one per item. Updating a single one leaves the others here.
    public private(set) var results: [UpdateResult] = []

    /// The jobs of the last series that was confirmed, in their order.
    private var series: [BrewJob] = []
    private var isStopping = false

    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let updates: UpdateStore
    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    @ObservationIgnored private let lookUp: @MainActor (CatalogItem.ID) -> CatalogItem?
    @ObservationIgnored private let openApps: OpenApps
    @ObservationIgnored private var asking: Task<Void, Never>?

    /// - Parameters:
    ///   - runner: The Homebrew to use, or `nil` while there is none.
    ///   - lookUp: Finds items in the catalog.
    public init(
        queue: BrewQueue,
        installed: InstalledStore,
        updates: UpdateStore,
        openApps: OpenApps = .none,
        runner: @escaping @MainActor () -> BrewRunner?,
        lookUp: @escaping @MainActor (CatalogItem.ID) -> CatalogItem?
    ) {
        self.queue = queue
        self.installed = installed
        self.updates = updates
        self.runner = runner
        self.lookUp = lookUp
        self.openApps = openApps
    }

    // MARK: State

    public func state(of id: CatalogItem.ID) -> UpdateState {
        if let activity = ItemActivity(of: id, in: queue, installed) { return .busy(activity) }
        guard installed.problem == nil, let here = installed.contents else { return .unknown }
        guard here.item(id) != nil, let item = updates.item(id) else { return .nothingNewer }
        if item.isHeld { return .held }
        return runner() == nil ? .noHomebrew : .available
    }

    /// What Update All would update.
    public var available: [OutdatedItem] {
        updates.isSettled ? (updates.items ?? []).filter { state(of: $0.id) == .available } : []
    }

    public func result(of id: CatalogItem.ID) -> UpdateResult? { results.first { $0.id == id } }

    /// `nil` when nothing was updated, or that was cleared.
    public var progress: UpdateProgress? {
        guard !series.isEmpty else { return nil }
        let notStarted = series.count { job in
            job.outcome == .cancelled && job.output.isEmpty && !results.contains { $0.id == job.item }
        }
        let own = results.filter { result in series.contains { $0.item == result.id } }
        return UpdateProgress(
            total: series.count,
            updated: own.count(where: \.isUpdated),
            failed: own.count { !$0.isUpdated },
            notStarted: notStarted,
            isStopping: isStopping
        )
    }

    /// What didn't work, as long as that still matters: not once it is up to date after all.
    public var failures: [UpdateResult] {
        results.filter { !$0.isUpdated && !(installed.item($0.id) != nil && updates.items != nil && updates.item($0.id) == nil) }
    }

    /// Forgets what became of the last updates. Not while they are going on.
    public func clearResults() {
        guard progress?.isOver != false else { return }
        results = []
        series = []
    }

    // MARK: Updating

    /// Opens the question and starts finding out what would change. Changes nothing.
    public func ask(about id: CatalogItem.ID) {
        guard state(of: id) == .available, let item = updates.item(id) else { return }
        ask(about: [item], isAll: false)
    }

    /// The same for everything that isn't held.
    public func askAboutAll() {
        ask(about: available, isAll: true)
    }

    private func ask(about items: [OutdatedItem], isAll: Bool) {
        guard check == nil, !items.isEmpty, let runner = runner() else { return }
        check = UpdateCheck(
            items: items, isAll: isAll, includesSelfUpdating: updates.includesSelfUpdating, runner: runner)
        lookIntoIt()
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
        guard let check, let plan = check.answer?.plan, !openApps.mustQuitFirst(plan.appUses) else { return }
        cancel()
        let items = plan.updates.compactMap { part in
            check.items.first { $0.id.token == part.name && $0.id.kind == part.kind }.map { (item: $0, part: part) }
        }
        // Something may have changed while the question was open. Then it has to be asked again.
        guard items.allSatisfy({ state(of: $0.item.id) == .available && installed.item($0.item.id)?.version == $0.item.oldVersion })
        else {
            let still = check.items.compactMap { updates.item($0.id) }.filter { state(of: $0.id) == .available }
            ask(about: still, isAll: check.isAll)
            return
        }

        if progress?.isOver != false {
            if check.isAll { clearResults() }
            series = []
            isStopping = false
        }
        let ids = Set(items.map(\.item.id))
        results.removeAll { ids.contains($0.id) }
        series.removeAll { job in job.outcome != nil && job.item.map(ids.contains) == true }
        // For several, what comes along can't be told apart by item. The question had it all.
        let others = items.count == 1 ? plan.needed + plan.followers : []
        let extras = items.count == 1 ? plan.extras : []
        let newExtras = extras.filter { installed.contents?.has($0) == false }
        series += items.map { item, _ in
            let command = BrewCommand.upgrade(
                [item.id.token], item.id.kind, includingSelfUpdating: check.includesSelfUpdating, dryRun: false)
            let uses = plan.apps.filter { $0.id == item.id }.compactMap(\.use)
            let turn = Turn()
            return queue.add(
                "Update \(item.item.displayName)",
                command,
                for: item.id,
                using: check.runner,
                retry: BrewJob.Retry(
                    isPossible: { [weak self] in self?.state(of: item.id) == .available },
                    start: { [weak self] in self?.ask(about: item.id) })
            ) { [self] result in
                await installed.catchUp()
                return finish(item, result, others: others, newExtras: newExtras, isStillOpen: turn.isStillOpen, command)
            } decide: { [openApps] in
                // It may have been opened again while this waited.
                turn.isStillOpen = openApps.mustQuitFirst(uses)
                return turn.isStillOpen ? nil : command
            }
        }
    }

    /// What was found out when it was the job's turn.
    private final class Turn {
        var isStillOpen = false
    }

    /// Looks at what is really there now, and keeps the result.
    private func finish(
        _ item: OutdatedItem, _ result: BrewResult, others: [ChangePart], newExtras: [ChangePart], isStillOpen: Bool, _ command: BrewCommand
    ) -> JobReport {
        if isStillOpen {
            let report = JobReport(stillOpen: item.item.displayName)
            results.append(UpdateResult(
                item: item.item, oldVersion: item.oldVersion, versionNow: item.oldVersion, isUpdated: false, report: report, words: BrewOutput()))
            return report
        }
        // After a failed read the list is still the old one, which proves nothing.
        let contents = installed.problem == nil ? installed.contents : nil
        let versionNow = contents.map { $0.item(item.id)?.version }
        let report = JobReport(
            updating: item.item.displayName,
            result,
            old: item.oldVersion,
            versionNow: versionNow,
            alsoUpdated: others.filter { part in
                guard let kind = part.kind, let now = contents?.item(named: part.name, kind: kind)?.version else { return false }
                return now != part.oldVersion
            }.map(\.displayName),
            newExtras: newExtras.filter { contents?.has($0) == true }.map(\.displayName)
        )
        // One that was stopped before its turn stays in the list as if nothing happened.
        if result.outcome != .cancelled || !result.output.isEmpty {
            let now = versionNow ?? nil
            results.append(UpdateResult(
                item: item.item,
                oldVersion: item.oldVersion,
                versionNow: now,
                isUpdated: now != nil && now != item.oldVersion,
                report: report,
                words: result.output.after(command)
            ))
        }
        return report
    }

    /// Stops the update that is going on, and doesn't start the rest.
    public func stop() {
        let unfinished = series.filter { $0.outcome == nil }
        guard !unfinished.isEmpty else { return }
        isStopping = true
        // From the back, so nothing starts in the meantime.
        unfinished.reversed().forEach(queue.cancel)
    }

    private func lookIntoIt() {
        guard let check else { return }
        asking = Task {
            await queue.routineJobsDone()
            // A job that just ended may have updated some of it.
            await installed.catchUp()
            guard !Task.isCancelled else { return }
            let inquiry = UpdateInquiry(
                runner: check.runner,
                includesSelfUpdating: check.includesSelfUpdating,
                installed: installed.contents,
                lookUp: lookUp,
                progress: { done in if self.check?.id == check.id { self.check?.checkedCount = done } }
            )
            let answer = await inquiry.answer(about: check.items)
            guard !Task.isCancelled, self.check?.id == check.id else { return }
            openApps.look()
            self.check?.answer = answer
            // The list must be out of date, or there would have been no button.
            if case .nothingToUpdate = answer { installed.startRefresh() }
        }
    }

    // MARK: Holding

    /// Whether an item can be held at its version, or that can be stopped.
    public func canHold(_ id: CatalogItem.ID) -> Bool {
        installed.problem == nil && installed.item(id)?.version != nil && runner() != nil
            && ItemActivity(of: id, in: queue, installed) == nil
    }

    /// Holds an item at the version it has, or stops that. Can be undone, so there is no question.
    public func setHeld(_ isHeld: Bool, _ id: CatalogItem.ID) {
        guard canHold(id), let item = installed.item(id), item.isHeld != isHeld, let runner = runner() else { return }
        let name = item.item.displayName
        queue.add(
            isHeld ? "Hold \(name) at its version" : "Stop holding \(name)",
            .hold(id, isHeld),
            for: id,
            using: runner
        ) { [installed] result in
            await installed.catchUp()
            let contents = installed.problem == nil ? installed.contents : nil
            return JobReport(
                holding: name,
                isHeld,
                result,
                version: item.version,
                isHeld: contents.map { $0.item(id)?.isHeld ?? false },
                updatesItself: item.updatesItself
            )
        }
    }
}

/// The question whether to update something.
public struct UpdateCheck: Identifiable, Sendable {
    public let id = UUID()
    public let items: [OutdatedItem]
    /// It is about everything that can be updated, even if that is only one thing.
    public let isAll: Bool
    /// `nil` while it is still being found out.
    public internal(set) var answer: UpdateAnswer?
    /// How many were looked at, when they have to be looked at one after another. Else `nil`.
    public internal(set) var checkedCount: Int?
    let includesSelfUpdating: Bool
    /// The Homebrew that was asked is also the one that does it.
    let runner: BrewRunner

    init(items: [OutdatedItem], isAll: Bool, includesSelfUpdating: Bool, runner: BrewRunner) {
        self.items = items
        self.isAll = isAll
        self.includesSelfUpdating = includesSelfUpdating
        self.runner = runner
    }
}
