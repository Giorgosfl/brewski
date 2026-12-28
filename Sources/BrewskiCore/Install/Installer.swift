import Foundation
import Observation

/// Installs things, always in the same steps: ask Homebrew what would happen, have the person
/// confirm that, and only then add it to the queue. The app has one, made in `AppDelegate`.
@MainActor
@Observable
public final class Installer {
    /// The question that is open. There is never more than one.
    public private(set) var check: InstallCheck?

    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    @ObservationIgnored private let lookUp: @MainActor (CatalogItem.ID) -> CatalogItem?
    @ObservationIgnored private let account: @MainActor () -> Account
    @ObservationIgnored private var asking: Task<Void, Never>?

    /// - Parameters:
    ///   - runner: The Homebrew to use, or `nil` while there is none.
    ///   - lookUp: Finds items in the catalog.
    public init(
        queue: BrewQueue,
        installed: InstalledStore,
        runner: @escaping @MainActor () -> BrewRunner?,
        lookUp: @escaping @MainActor (CatalogItem.ID) -> CatalogItem?,
        account: @escaping @MainActor () -> Account = { .current }
    ) {
        self.account = account
        self.queue = queue
        self.installed = installed
        self.runner = runner
        self.lookUp = lookUp
    }

    public func state(of item: CatalogItem) -> InstallState {
        InstallState(
            of: item,
            activity: ItemActivity(of: item.id, in: queue, installed),
            installed: installed.state(of: item.id),
            isChecking: installed.isRefreshing,
            hasHomebrew: runner() != nil
        )
    }

    /// Opens the question and starts looking up what would happen. Changes nothing.
    public func ask(about item: CatalogItem) {
        guard check == nil, state(of: item) == .available, let runner = runner() else { return }
        check = InstallCheck(item: item, runner: runner)
        lookIntoIt()
    }

    /// After a failure.
    public func tryAgain() {
        guard let check, let answer = check.answer, !answer.allowsInstalling else { return }
        self.check?.answer = nil
        lookIntoIt()
    }

    /// Closes the question, and stops looking if that was still going on.
    public func cancel() {
        asking?.cancel()
        asking = nil
        check = nil
    }

    /// Only does something when there is an answer to say yes to. Pressing twice does it once.
    public func confirm() {
        guard let check, let answer = check.answer, answer.allowsInstalling else { return }
        cancel()
        // Something may have changed while the question was open.
        guard state(of: check.item) == .available else { return }

        let item = check.item
        let plan: InstallPlan? = if case .plan(let plan, _) = answer { plan } else { nil }
        let extras = plan?.extras ?? []
        let confirmed = Set((plan?.existing ?? []).map(\.path))
        let isTakingOver = !confirmed.isEmpty
        let turn = Turn()
        queue.add(
            isTakingOver ? "Take over \(item.displayName)" : "Install \(item.displayName)",
            .install(item.id, takingOver: isTakingOver, dryRun: false),
            for: item.id,
            using: check.runner,
            retry: BrewJob.Retry(
                isPossible: { [weak self] in self?.state(of: item) == .available },
                start: { [weak self] in self?.ask(about: item) })
        ) { [installed] result in
            await installed.catchUp()
            if let path = turn.newPath {
                return JobReport(
                    "\(path) turned up while this was waiting, so nothing was changed.",
                    advice: "Try again: Brewski then asks what to do with it.")
            }
            // After a failed read the list is still the old one, which proves nothing.
            let contents = installed.problem == nil ? installed.contents : nil
            return JobReport(
                installing: item.displayName,
                result,
                isInstalled: contents.map { $0.item(item.id) != nil },
                newExtras: extras.filter { contents?.has($0) == true }.map(\.displayName),
                takingOver: turn.isTakingOver
            )
        } decide: {
            // Something can have come or gone while this waited. Only what was in the question is taken over.
            let now = Set(check.targets.filter { (try? FileManager.default.attributesOfItem(atPath: $0)) != nil })
            turn.newPath = now.subtracting(confirmed).min()
            turn.isTakingOver = !now.isEmpty
            return turn.newPath == nil ? .install(item.id, takingOver: turn.isTakingOver, dryRun: false) : nil
        }
    }

    /// What was found out when it was the job's turn.
    private final class Turn {
        /// Something that is in the way and wasn't in the question.
        var newPath: String?
        var isTakingOver = false
    }

    /// What Homebrew says about the app itself and the apps that come along. The dry run says little about those.
    private func descriptions(of item: CatalogItem, with extras: [ChangePart], _ runner: BrewRunner) async -> [AppDescription] {
        let apps = (item.kind == .app ? [item.token] : []) + extras.filter { $0.kind == .app }.map(\.name)
        guard !apps.isEmpty else { return [] }
        let reading = await runner.read(.info(ofApps: apps))
        guard reading.outcome == .succeeded else { return [] }
        return (try? AppDescription.all(in: reading.data)) ?? []
    }

    /// Where the apps are that Homebrew installed, with the name of the item.
    private func ownApps(_ runner: BrewRunner) async -> [String: String] {
        let apps = installed.contents?.items.filter { $0.id.kind == .app } ?? []
        return await AppRecord.places(of: apps, using: runner)
    }

    private func lookIntoIt() {
        guard let check else { return }
        asking = Task {
            await queue.routineJobsDone()
            // A job that just ended may have installed it, or some of its extras.
            await installed.catchUp()
            guard !Task.isCancelled else { return }
            let reading = await check.runner.read(.install(check.item.id, dryRun: true))
            guard !Task.isCancelled, self.check?.id == check.id else { return }
            var answer = InstallAnswer(reading, for: check.item, lookUp: lookUp)
            if case .plan(var plan, let remarks) = answer {
                let described = await descriptions(of: check.item, with: plan.extras, check.runner)
                var obstacles = described.flatMap { $0.obstacles(owners: [:]) }
                if !obstacles.isEmpty {
                    let owners = await ownApps(check.runner)
                    obstacles = described.flatMap { $0.obstacles(owners: owners) }
                }
                guard !Task.isCancelled, self.check?.id == check.id else { return }
                plan.password = described.contains(where: \.needsPassword) ? .certain : .notKnown
                plan.existing = obstacles.compactMap { if case .app(let app) = $0 { app } else { nil } }
                self.check?.targets = described.flatMap(\.targets).map(\.path)
                answer = (plan.password.refusal(for: account()) ?? JobReport(obstacles))
                    .map { .failed($0, BrewOutput(lines: reading.lines.trimmed)) } ?? .plan(plan, remarks: remarks)
            }
            self.check?.answer = answer
            // The list must be out of date, or there would have been no button.
            if case .nothingToInstall = answer { installed.startRefresh() }
        }
    }
}

/// The question whether to install something.
public struct InstallCheck: Identifiable, Sendable {
    public let id = UUID()
    public let item: CatalogItem
    /// `nil` while Homebrew is still working it out.
    public internal(set) var answer: InstallAnswer?
    /// Everything that gets a place of its own outside Homebrew's folder.
    var targets: [String] = []
    /// The Homebrew that was asked is also the one that does it.
    let runner: BrewRunner
}
