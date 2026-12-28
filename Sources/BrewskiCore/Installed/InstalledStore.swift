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
    public private(set) var problem: Trouble?
    public private(set) var isRefreshing = false
    /// `true` from the moment a job ends until the list has been read again. Until then the job
    /// is over but its effect isn't in `contents` yet.
    public private(set) var isCatchingUp = false

    /// Reading normally takes a second. After a while someone should know that it is still going on.
    public private(set) var isTakingLong = false

    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    @ObservationIgnored private let patience: Duration
    /// The parts of the read that is going on.
    @ObservationIgnored private var parts: [Task<Void, Never>] = []
    /// The newest read, which may be waiting for the one before it.
    @ObservationIgnored private var newest: Task<Void, Never>?
    /// The newest read, as long as it hasn't started.
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var unfinishedCount = 0
    @ObservationIgnored private var companions: [@MainActor () async -> Void] = []
    /// The Homebrew that `contents` is about.
    @ObservationIgnored private var source: BrewRunner?

    /// - Parameter runner: The Homebrew to ask, or `nil` while there is none. Nothing is read then.
    /// - Parameter patience: How long a read may take before `isTakingLong` says so.
    public init(queue: BrewQueue, patience: Duration = .seconds(60), runner: @escaping @MainActor () -> BrewRunner?) {
        self.patience = patience
        self.runner = runner
        queue.whenJobEnds { [weak self] _ in
            guard let self else { return }
            isCatchingUp = true
            startRefresh()
        }
    }

    /// Where something is on this Mac. `nil` without Homebrew.
    public func whereabouts(of item: InstalledItem) async -> AppPlaces.Whereabouts? {
        guard let runner = runner() else { return nil }
        return await AppPlaces.whereabouts(of: item, using: runner)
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

    /// For when someone doesn't want to wait for a read any longer: stops it and begins a new one.
    public func startOver() {
        startRefresh()
        parts.forEach { $0.cancel() }
    }

    private func read() async {
        parts = companions.map { companion in Task { await companion() } } + [Task { await readInstalled() }]
        let watch = Task {
            try await Task.sleep(for: patience)
            isTakingLong = true
        }
        for part in parts { await part.value }
        parts = []
        watch.cancel()
        if isTakingLong { isTakingLong = false }
    }

    private func readInstalled() async {
        guard let runner = runner() else {
            // That there is no Homebrew is said for all of Brewski. A read can have failed just before that was known.
            if problem != nil { problem = nil }
            return
        }
        // Another Homebrew has other things.
        if let source, source != runner { (contents, problem) = (nil, nil) }
        source = runner
        do {
            let latest = try await InstalledReader(runner: runner).read()
            // Another one was chosen meanwhile, and a read of that one follows.
            guard source == self.runner() ?? source else { return }
            // Most reads find nothing new. Then nothing on screen has to be drawn again.
            if latest != contents { contents = latest }
            if problem != nil { problem = nil }
        } catch {
            // Gone since it was asked. That is said for all of Brewski, and isn't a problem of this list.
            guard self.runner() == runner else { return }
            problem = error
        }
    }
}
