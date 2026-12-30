import Foundation
import Observation

/// For which installed things there is a newer version. The app has one, made in `AppDelegate`.
///
/// There are two steps. `check()` has Homebrew get its newest list, which needs the internet. What is
/// outdated according to that list is read along with every read of `InstalledStore`.
@MainActor
@Observable
public final class UpdateStore {
    /// Also apps that Homebrew leaves alone because they update themselves and it can't tell whether
    /// they did. Remembered.
    public var includesSelfUpdating: Bool {
        didSet {
            guard includesSelfUpdating != oldValue else { return }
            defaults.set(includesSelfUpdating, forKey: Self.optionKey)
            Task { await read() }
        }
    }

    /// How often Brewski looks by itself. Remembered.
    public var schedule: UpdateSchedule {
        didSet { defaults.set(schedule.rawValue, forKey: Self.scheduleKey) }
    }

    /// When Homebrew last got the newest list for Brewski. Remembered.
    public private(set) var lastChecked: Date?
    public private(set) var isChecking = false
    /// Set while the last check failed, so the list is older than it should be.
    public private(set) var checkProblem: Trouble?
    /// Set while the last read failed. The last good answer is still in `items`.
    public private(set) var readProblem: Trouble?

    /// `nil` until it has been read once.
    private var entries: [CatalogItem.ID: OutdatedEntry]?
    /// In Homebrew's order.
    private var order: [CatalogItem.ID] = []
    /// What `includesSelfUpdating` was for `entries`.
    private var entriesIncludeSelfUpdating = false
    private var isReading = false

    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var lastAttempt: Date?
    @ObservationIgnored private var readCount = 0
    @ObservationIgnored private var checkHandlers: [@MainActor () -> Void] = []
    /// The Homebrew that everything here is about.
    @ObservationIgnored private var source: BrewRunner?

    private static let optionKey = "includesSelfUpdatingApps"
    private static let lastCheckedKey = "lastUpdateCheck"
    private static let scheduleKey = "updateSchedule"

    /// - Parameter runner: The Homebrew to ask, or `nil` while there is none.
    public convenience init(queue: BrewQueue, installed: InstalledStore, runner: @escaping @MainActor () -> BrewRunner?) {
        self.init(queue: queue, installed: installed, defaults: .standard, now: { Date() }, runner: runner)
    }

    init(
        queue: BrewQueue,
        installed: InstalledStore,
        defaults: UserDefaults,
        now: @escaping () -> Date,
        runner: @escaping @MainActor () -> BrewRunner?
    ) {
        self.queue = queue
        self.installed = installed
        self.defaults = defaults
        self.now = now
        self.runner = runner
        includesSelfUpdating = defaults.bool(forKey: Self.optionKey)
        // Something unknown, for example from a newer version, counts as no choice.
        schedule = (defaults.object(forKey: Self.scheduleKey) as? String).flatMap(UpdateSchedule.init) ?? .everySixHours
        lastChecked = defaults.object(forKey: Self.lastCheckedKey) as? Date
        installed.alongEveryRead { [weak self] in await self?.read() }
    }

    // MARK: What is outdated

    /// Everything Homebrew calls outdated, by name. Held items too. `nil` until that is known.
    public var items: [OutdatedItem]? {
        guard let entries else { return nil }
        return order.compactMap { entries[$0] }.map(item).sorted { CatalogItem.isBefore($0.item, $1.item) }
    }

    /// How many there are to update, so without what is held.
    public var count: Int { entries?.values.count { !$0.isHeld } ?? 0 }

    /// `count` in words. Never says that there are none if that isn't certain.
    public var title: String {
        let isUncertain = checkProblem != nil || readProblem != nil
        switch count {
        case 0 where isUncertain: return "Couldn't check for updates"
        case 0 where entries == nil: return "Updates not known yet"
        case 0: return lastChecked == nil ? "Not checked for updates yet" : "No updates found"
        default: return (count == 1 ? "1 update" : "\(count.formatted()) updates") + (isUncertain ? ", last check failed" : "")
        }
    }

    /// `nil` when there is no newer version, but also when that isn't known.
    public func item(_ id: CatalogItem.ID) -> OutdatedItem? { entries?[Self.key(id)].map(item) }

    /// Whether `items` is an answer to another question than the one `includesSelfUpdating` asks now.
    public var isCatchingUp: Bool { entries != nil && entriesIncludeSelfUpdating != includesSelfUpdating && isReading }

    /// Whether `nil` from `item(_:)` means that there is no newer version, going by the list Homebrew has.
    var areKnown: Bool { entries != nil && readProblem == nil }

    /// Whether `items` can be gone by to update all of them.
    var isSettled: Bool { entries != nil && entriesIncludeSelfUpdating == includesSelfUpdating && !isChecking }

    private func item(_ entry: OutdatedEntry) -> OutdatedItem {
        let known = installed.contents?.item(named: entry.name, kind: entry.kind)
        return OutdatedItem(
            item: known?.item ?? CatalogItem(kind: entry.kind, token: entry.name, displayName: entry.name),
            // With several, the one in use is what someone has.
            oldVersion: known?.version ?? entry.installedVersions.last,
            newVersion: entry.newVersion,
            isHeld: entry.isHeld,
            updatesItself: known?.updatesItself ?? false
        )
    }

    /// Homebrew leaves the source of an app out of its answer.
    private static func key(_ id: CatalogItem.ID) -> CatalogItem.ID {
        guard id.kind == .app, let name = id.token.split(separator: "/").last else { return id }
        return CatalogItem.ID(kind: .app, token: String(name))
    }

    private func read() async {
        guard let runner = runner() else { return }
        if let source, source != runner { forget() }
        source = runner
        readCount += 1
        let number = readCount
        isReading = true
        let option = includesSelfUpdating
        let answer: Result<[OutdatedEntry], Trouble>
        do {
            answer = .success(try await OutdatedReader(runner: runner).read(includingSelfUpdating: option))
        } catch {
            answer = .failure(error)
        }
        // A newer read has started since, perhaps with the option changed. That one counts.
        guard number == readCount else { return }
        isReading = false
        switch answer {
        case .success(let latest):
            let keys = latest.map { Self.key(CatalogItem.ID(kind: $0.kind, token: $0.name)) }
            let found = Dictionary(zip(keys, latest), uniquingKeysWith: { first, _ in first })
            // Most reads find nothing new. Then nothing on screen has to be drawn again.
            if found != entries { (entries, order) = (found, keys) }
            entriesIncludeSelfUpdating = option
            readProblem = nil
        case .failure(let problem):
            readProblem = problem
        }
    }

    /// Another Homebrew has other things, and a list of its own that nobody has checked yet.
    private func forget() {
        (entries, order, readProblem, checkProblem) = (nil, [], nil, nil)
        (lastChecked, lastAttempt) = (nil, nil)
        defaults.set(nil, forKey: Self.lastCheckedKey)
    }

    // MARK: Checking

    /// Not while something else runs: what was confirmed must not change before it is done.
    public var canCheck: Bool { !isChecking && !queue.isBusy && runner() != nil }

    /// Has Homebrew get its newest list, and reads what is outdated then.
    public func check() {
        guard canCheck, let runner = runner() else { return }
        isChecking = true
        lastAttempt = now()
        let job = queue.add("Check for updates", .checkForUpdates, using: runner, isRoutine: true)
        Task {
            let result = await job.result()
            // It has started a read already. Also after a failure, because part of it may have worked.
            await installed.catchUp()
            switch result.outcome {
            case .succeeded:
                checkProblem = nil
                lastChecked = now()
                defaults.set(lastChecked, forKey: Self.lastCheckedKey)
            case .cancelled:
                break
            case .failed, .couldNotStart:
                checkProblem = Trouble(result.outcome, result.output.after(job.command))
            }
            isChecking = false
            if result.outcome == .succeeded { checkHandlers.forEach { $0() } }
        }
    }

    /// Calls `handler` after every check that worked, once it is known what is outdated.
    func afterEveryCheck(_ handler: @escaping @MainActor () -> Void) {
        checkHandlers.append(handler)
    }

    /// For moments at which Brewski may look by itself: checks if the last time is long enough ago
    /// for `schedule`.
    public func checkIfDue() {
        if schedule.isDue(last: lastChecked, lastAttempt: lastAttempt, now: now()) { check() }
    }
}
