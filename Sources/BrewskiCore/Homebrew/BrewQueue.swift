import Foundation
import Observation

/// Runs commands that change something, one at a time and in the order they were added.
///
/// The app has one of these. A command that fails or is cancelled doesn't affect the ones after it.
@MainActor
@Observable
public final class BrewQueue {
    /// Everything that was added, oldest first: ended, then running, then waiting.
    /// A job that was cancelled while it waited keeps its place.
    public private(set) var jobs: [BrewJob] = []

    /// Set once Brewski is about to quit. Nothing starts any more.
    private var isClosed = false
    /// How often a running job shows new output. Thousands of lines then cost as much as one.
    @ObservationIgnored private let updateInterval: Duration
    @ObservationIgnored private let endedLimit: Int
    @ObservationIgnored private var endHandlers: [(BrewJob) -> Void] = []

    public convenience init() {
        self.init(updateInterval: .milliseconds(100))
    }

    init(updateInterval: Duration, endedLimit: Int = 200) {
        self.updateInterval = updateInterval
        self.endedLimit = endedLimit
    }

    public var current: BrewJob? { jobs.first { $0.state == .running || $0.state == .stopping } }
    public var waiting: [BrewJob] { jobs.filter { $0.state == .waiting } }
    public var ended: [BrewJob] { jobs.filter { $0.outcome != nil } }
    public var isBusy: Bool { jobs.contains { $0.outcome == nil } }
    /// Whether anything runs or waits that someone asked for. Not so for looking for updates, which
    /// can be stopped without asking.
    public var isBusyWithChanges: Bool { jobs.contains { $0.outcome == nil && !$0.isRoutine } }

    /// The job for this item that is running or waiting, if there is one.
    public func job(for item: CatalogItem.ID) -> BrewJob? {
        jobs.first { $0.item == item && $0.outcome == nil }
    }

    /// Calls `handler` every time a job ends, whatever its outcome, before anything else gets to
    /// see that it has. Not while quitting.
    func whenJobEnds(_ handler: @escaping (BrewJob) -> Void) {
        endHandlers.append(handler)
    }

    /// Adds a command, and starts it if nothing else is running.
    /// - Parameters:
    ///   - title: What it does in plain words, for example "Install Firefox".
    ///   - item: What it is about, so other parts of the app can find it with `job(for:)`.
    ///   - report: Puts into words what became of it, once it has ended. It can take its time, for
    ///     example to wait for `InstalledStore.catchUp()`. Not used while quitting.
    ///   - isRoutine: It installs, updates and removes nothing, and may start by itself. It is
    ///     forgotten once it has ended, so whoever adds it has to say so if it didn't work.
    ///   - decide: Has the last word when it is the job's turn, before anything is started: gives the
    ///     command to run, or `nil` to leave it. The job then ends as cancelled, without output.
    ///     Nothing else in the queue runs in the meantime. Only reads.
    @discardableResult
    public func add(
        _ title: String,
        _ command: BrewCommand,
        for item: CatalogItem.ID? = nil,
        using runner: BrewRunner,
        isRoutine: Bool = false,
        report: (@MainActor (BrewResult) async -> JobReport)? = nil,
        decide: (@MainActor () async -> BrewCommand?)? = nil
    ) -> BrewJob {
        let job = BrewJob(
            title: title, command: command, item: item, isRoutine: isRoutine, runner: runner, decide: decide,
            makeReport: report)
        jobs.append(job)
        if isClosed {
            job.end(BrewResult(outcome: .cancelled, output: BrewOutput()))
        } else {
            job.whenEnded = { [weak self] job in
                guard let self, !isClosed else { return }
                endHandlers.forEach { $0(job) }
                if job.isRoutine { jobs.removeAll { $0 === job } }
                job.startReport()
            }
            startNext()
        }
        return job
    }

    /// Stops the job if it is running, or takes its turn away if it is waiting.
    public func cancel(_ job: BrewJob) {
        job.cancel()
    }

    /// Waits while a routine job is unfinished. It can change what Homebrew knows, and so what would
    /// happen: ask Homebrew about that only afterwards.
    func routineJobsDone() async {
        while let job = jobs.first(where: { $0.isRoutine && $0.outcome == nil }) { _ = await job.result() }
    }

    /// For quitting: stops everything, starts nothing new and returns when nothing runs any more.
    public func close() async {
        isClosed = true
        waiting.forEach { $0.cancel() }
        if let current {
            current.cancel()
            _ = await current.result()
        }
    }

    /// Forgets the jobs that have ended.
    public func clearEnded() {
        jobs.removeAll { $0.outcome != nil }
    }

    private func startNext() {
        guard !isClosed, current == nil, let next = waiting.first else { return }
        next.start(updateInterval: updateInterval)
        Task {
            _ = await next.result()
            let surplus = ended.count - endedLimit
            if surplus > 0 {
                let oldest = Set(ended.prefix(surplus).map(\.id))
                jobs.removeAll { oldest.contains($0.id) }
            }
            startNext()
        }
    }
}

/// One command in the queue, and what became of it.
@MainActor
@Observable
public final class BrewJob: Identifiable {
    public enum State: Hashable, Sendable {
        case waiting
        case running
        /// Cancel was pressed, and `brew` is tidying up.
        case stopping
        case ended(BrewOutcome)
    }

    public nonisolated let id = UUID()
    public let title: String
    /// Can still change until it starts, if it came with a way to decide.
    public private(set) var command: BrewCommand
    public let item: CatalogItem.ID?
    /// See `BrewQueue.add`.
    public let isRoutine: Bool

    public private(set) var state = State.waiting
    /// What it has printed. Updated a few times a second while it runs, and complete once it has ended.
    public private(set) var output = BrewOutput()

    /// What became of it, in words. For jobs that came with a way to tell.
    public private(set) var report: JobReport?
    /// It has ended, and `report` will follow in a moment.
    public private(set) var isReportComing = false
    /// It is its turn, but whether to go ahead is still being looked at. Nothing has been started.
    public private(set) var isDeciding = false

    public var outcome: BrewOutcome? {
        if case .ended(let outcome) = state { outcome } else { nil }
    }

    @ObservationIgnored private let runner: BrewRunner
    @ObservationIgnored private var makeReport: (@MainActor (BrewResult) async -> JobReport)?
    @ObservationIgnored private var decide: (@MainActor () async -> BrewCommand?)?
    @ObservationIgnored private var deciding: Task<Void, Never>?
    @ObservationIgnored private var run: BrewRun?
    @ObservationIgnored fileprivate var whenEnded: ((BrewJob) -> Void)?
    @ObservationIgnored private var waitingForResult: [CheckedContinuation<BrewResult, Never>] = []

    init(
        title: String,
        command: BrewCommand,
        item: CatalogItem.ID?,
        isRoutine: Bool,
        runner: BrewRunner,
        decide: (@MainActor () async -> BrewCommand?)?,
        makeReport: (@MainActor (BrewResult) async -> JobReport)?
    ) {
        self.title = title
        self.command = command
        self.item = item
        self.isRoutine = isRoutine
        self.runner = runner
        self.decide = decide
        self.makeReport = makeReport
    }

    /// Waits until it has ended. Can be asked for more than once, also afterwards.
    public func result() async -> BrewResult {
        if let outcome { return BrewResult(outcome: outcome, output: output) }
        return await withCheckedContinuation { waitingForResult.append($0) }
    }

    fileprivate func start(updateInterval: Duration) {
        state = .running
        guard let decide else { return launch(updateInterval: updateInterval) }
        self.decide = nil
        isDeciding = true
        deciding = Task {
            let decided = await decide()
            isDeciding = false
            deciding = nil
            // Also not if it was cancelled meanwhile, whatever was decided.
            guard state == .running, let decided else { return end(BrewResult(outcome: .cancelled, output: BrewOutput())) }
            command = decided
            launch(updateInterval: updateInterval)
        }
    }

    private func launch(updateInterval: Duration) {
        let run = runner.start(command)
        self.run = run

        let updates = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: updateInterval)
                guard !Task.isCancelled else { return }
                let latest = run.output
                if latest.revision != output.revision { output = latest }
            }
        }
        Task {
            let result = await run.result()
            updates.cancel()
            end(result)
        }
    }

    fileprivate func cancel() {
        switch state {
        case .waiting:
            end(BrewResult(outcome: .cancelled, output: BrewOutput()))
        case .running:
            state = .stopping
            deciding?.cancel()
            run?.cancel()
        case .stopping, .ended:
            break
        }
    }

    /// After the handlers for its end, so the report can count on what they started.
    fileprivate func startReport() {
        guard let outcome, let makeReport else { return }
        self.makeReport = nil
        isReportComing = true
        Task {
            report = await makeReport(BrewResult(outcome: outcome, output: output))
            isReportComing = false
        }
    }

    fileprivate func end(_ result: BrewResult) {
        output = result.output
        state = .ended(result.outcome)
        run = nil
        whenEnded?(self)
        whenEnded = nil
        waitingForResult.forEach { $0.resume(returning: result) }
        waitingForResult = []
    }
}
