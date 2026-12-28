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
    @ObservationIgnored private var asking: Task<Void, Never>?

    /// - Parameters:
    ///   - runner: The Homebrew to use, or `nil` while there is none.
    ///   - lookUp: Finds items in the catalog.
    public init(
        queue: BrewQueue,
        installed: InstalledStore,
        runner: @escaping @MainActor () -> BrewRunner?,
        lookUp: @escaping @MainActor (CatalogItem.ID) -> CatalogItem?
    ) {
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
        let extras = if case .plan(let plan, _) = answer { plan.extras } else { [InstallPlan.Part]() }
        queue.add(
            "Install \(item.displayName)",
            .install(item.id, dryRun: false),
            for: item.id,
            using: check.runner
        ) { [installed] result in
            await installed.catchUp()
            // After a failed read the list is still the old one, which proves nothing.
            let contents = installed.problem == nil ? installed.contents : nil
            return JobReport(
                installing: item.displayName,
                result,
                isInstalled: contents.map { $0.item(item.id) != nil },
                newExtras: extras.filter { contents?.has($0) == true }.map(\.displayName)
            )
        }
    }

    private func lookIntoIt() {
        guard let check else { return }
        asking = Task {
            // A job that just ended may have installed it, or some of its extras.
            await installed.catchUp()
            guard !Task.isCancelled else { return }
            let reading = await check.runner.read(.install(check.item.id, dryRun: true))
            guard !Task.isCancelled, self.check?.id == check.id else { return }
            let answer = InstallAnswer(reading, for: check.item, lookUp: lookUp)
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
    /// The Homebrew that was asked is also the one that does it.
    let runner: BrewRunner
}

extension InstalledContents {
    fileprivate func has(_ part: InstallPlan.Part) -> Bool {
        let kinds = part.kind.map { [$0] } ?? CatalogItem.Kind.allCases
        return kinds.contains { item(named: part.name, kind: $0) != nil }
    }
}
