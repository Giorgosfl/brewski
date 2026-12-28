import Observation

/// What is installed on this Mac, for the whole app. There is one, made in `AppDelegate`.
///
/// It reads again by itself after every job in the queue, whatever its outcome.
@MainActor
@Observable
public final class InstalledStore {
    /// `nil` until it has been read once. A read that fails leaves the last good answer here.
    public private(set) var contents: InstalledContents?
    /// Set while the last read failed, so `contents` is missing or may be out of date.
    public private(set) var problem: InstalledProblem?
    public private(set) var isRefreshing = false
    /// `true` from the moment a job ends until the list has been read again. Until then the job
    /// is over but its effect isn't in `contents` yet.
    public private(set) var isCatchingUp = false

    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    /// The newest read, which may be waiting for the one before it.
    @ObservationIgnored private var newest: Task<Void, Never>?
    /// The newest read, as long as it hasn't started.
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var unfinishedCount = 0
    @ObservationIgnored private var companions: [@MainActor () async -> Void] = []

    /// - Parameter runner: The Homebrew to ask, or `nil` while there is none. Nothing is read then.
    public init(queue: BrewQueue, runner: @escaping @MainActor () -> BrewRunner?) {
        self.runner = runner
        queue.whenJobEnds { [weak self] _ in
            guard let self else { return }
            isCatchingUp = true
            startRefresh()
        }
    }

    public func state(of id: CatalogItem.ID) -> InstalledState {
        guard let contents else { return .unknown }
        return contents.item(id).map(InstalledState.installed) ?? .notInstalled
    }

    /// `nil` when it isn't installed, but also when that isn't known. See `state(of:)`.
    public func item(_ id: CatalogItem.ID) -> InstalledItem? {
        contents?.item(id)
    }

    /// Reads what is installed, and returns once that is done. What it finds is never older than
    /// the call: if a read is already busy, another one follows it.
    public func refresh() async {
        await startRefresh().value
    }

    /// For after a job: returns once its effect is in `contents`. Doesn't start a read of its own.
    public func catchUp() async {
        while isCatchingUp, let newest { await newest.value }
    }

    /// The same as `refresh()` without waiting. Calling it often is fine: at most one read runs and one waits.
    @discardableResult
    public func startRefresh() -> Task<Void, Never> {
        if let waiting { return waiting }
        let previous = newest
        let task = Task {
            await previous?.value
            waiting = nil
            await read()
            unfinishedCount -= 1
            if unfinishedCount == 0 {
                isRefreshing = false
                isCatchingUp = false
            }
        }
        waiting = task
        newest = task
        unfinishedCount += 1
        isRefreshing = true
        return task
    }

    /// Runs `companion` along with every read, for something else that has to be looked at again at
    /// the same moments. The read isn't over until it is done.
    func alongEveryRead(_ companion: @escaping @MainActor () async -> Void) {
        companions.append(companion)
    }

    private func read() async {
        let others = companions.map { companion in Task { await companion() } }
        await readInstalled()
        for other in others { await other.value }
    }

    private func readInstalled() async {
        guard let runner = runner() else { return }
        do {
            let latest = try await InstalledReader(runner: runner).read()
            // Most reads find nothing new. Then nothing on screen has to be drawn again.
            if latest != contents { contents = latest }
            if problem != nil { problem = nil }
        } catch {
            problem = error
        }
    }
}
