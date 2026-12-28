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
    @ObservationIgnored private var requestHandlers: [(BrewJob) -> Void] = []
    /// `nil` when nobody can be asked for the password. What needs it then fails.
    @ObservationIgnored private let passwords: PasswordHelper?
    @ObservationIgnored private let account: @MainActor () -> Account
    /// How long a job may be silent before `BrewJob.quietTime` says so.
    @ObservationIgnored private let quietLimit: Duration
    @ObservationIgnored private let now: @MainActor () -> SuspendingClock.Instant

    /// A big download or a build is easily silent for a minute, and that is nothing to bother anyone with.
    public static let usualQuietLimit = Duration.seconds(180)

    /// - Parameter passwords: How jobs ask for the admin password. In the app, `PasswordHelper.forApp()`.
    public convenience init(passwords: PasswordHelper? = nil, quietLimit: Duration = usualQuietLimit) {
        self.init(passwords: passwords, updateInterval: .milliseconds(100), quietLimit: quietLimit)
    }

    init(
        passwords: PasswordHelper? = nil, account: @escaping @MainActor () -> Account = { .current },
        updateInterval: Duration, endedLimit: Int = 200, quietLimit: Duration = usualQuietLimit,
        now: @escaping @MainActor () -> SuspendingClock.Instant = { .now }
    ) {
        self.quietLimit = quietLimit
        self.now = now
        self.passwords = passwords
        self.account = account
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

    /// Calls `handler` every time the running job asks for the password, and when it no longer does.
    /// See `BrewJob.passwordRequest`.
    public func whenPasswordRequestChanges(_ handler: @escaping (BrewJob) -> Void) {
        requestHandlers.append(handler)
    }

    /// Adds a command, and starts it if nothing else is running.
    /// - Parameters:
    ///   - title: What it does in plain words, for example "Install Firefox".
    ///   - item: What it is about, so other parts of the app can find it with `job(for:)`.
    ///   - report: Puts into words what became of it, once it has ended. It can take its time, for
    ///     example to wait for `InstalledStore.catchUp()`. Not used while quitting.
    ///   - isRoutine: It installs, updates and removes nothing, and may start by itself. It is
    ///     forgotten once it has ended, so whoever adds it has to say so if it didn't work.
    ///   - retry: How to do it again after a failure. Only opens the question again.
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
        retry: BrewJob.Retry? = nil,
        report: (@MainActor (BrewResult) async -> JobReport)? = nil,
        decide: (@MainActor () async -> BrewCommand?)? = nil
    ) -> BrewJob {
        let job = BrewJob(
            title: title, command: command, item: item, isRoutine: isRoutine, runner: runner, retry: retry,
            quietLimit: quietLimit, now: now, decide: decide, makeReport: report)
        jobs.append(job)
        if isClosed {
            job.end(BrewResult(outcome: .cancelled, output: BrewOutput()))
        } else {
            job.whenPasswordRequestChanges = { [weak self] job in self?.requestHandlers.forEach { $0(job) } }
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
            current.leaveAdministratorAlone()
            _ = await current.result()
        }
    }

    /// Forgets the jobs that have ended.
    public func clearEnded() {
        jobs.removeAll { $0.outcome != nil }
    }

    private func startNext() {
        guard !isClosed, current == nil, let next = waiting.first else { return }
        // Routine jobs start by themselves, so nobody may be there, and nobody would know what it is for.
        // For a standard account no password would do.
        next.start(updateInterval: updateInterval, passwords: next.isRoutine || account() == .standard ? nil : passwords)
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
    /// Where an install or update is, as far as its output says. `nil` for anything without steps.
    public private(set) var steps: BrewSteps?

    /// What became of it, in words. For jobs that came with a way to tell.
    public private(set) var report: JobReport?
    /// It has ended, and `report` will follow in a moment.
    public private(set) var isReportComing = false
    /// It is its turn, but whether to go ahead is still being looked at. Nothing has been started.
    public private(set) var isDeciding = false
    /// It waits until someone types the password, or cancels it. Nothing else happens in the meantime.
    /// Answer with `answer(_:with:)`. To give none, cancel the job.
    public private(set) var passwordRequest: PasswordRequest?
    /// It is being stopped, but a step that runs as administrator has to finish first.
    public private(set) var isWaitingForAdministrator = false
    /// For how long nothing was heard from it, once that is longer than usual. That doesn't mean that
    /// anything is wrong. Never while it waits for the password.
    public private(set) var quietTime: Duration?

    /// How to do the same again.
    public struct Retry {
        let isPossible: @MainActor () -> Bool
        let start: @MainActor () -> Void

        init(isPossible: @escaping @MainActor () -> Bool, start: @escaping @MainActor () -> Void) {
            self.isPossible = isPossible
            self.start = start
        }
    }

    /// It didn't work, and can be asked again.
    public var canRetry: Bool {
        guard let retry, report != nil else { return false }
        return switch outcome {
        case .failed, .couldNotStart: retry.isPossible()
        // Left alone at the last moment, and not because someone cancelled it.
        case .cancelled: wasLeftAlone && retry.isPossible()
        case .succeeded, nil: false
        }
    }

    /// Opens the question about it again. Changes nothing by itself.
    public func askAgain() {
        if canRetry { retry?.start() }
    }

    public var outcome: BrewOutcome? {
        if case .ended(let outcome) = state { outcome } else { nil }
    }

    @ObservationIgnored private let runner: BrewRunner
    @ObservationIgnored private let retry: Retry?
    @ObservationIgnored private let quietLimit: Duration
    /// Doesn't count while the Mac sleeps.
    @ObservationIgnored private let now: @MainActor () -> SuspendingClock.Instant
    @ObservationIgnored private var lastHeard: SuspendingClock.Instant
    @ObservationIgnored private var wasLeftAlone = false
    @ObservationIgnored private var makeReport: (@MainActor (BrewResult) async -> JobReport)?
    @ObservationIgnored private var decide: (@MainActor () async -> BrewCommand?)?
    @ObservationIgnored private var deciding: Task<Void, Never>?
    @ObservationIgnored private var run: BrewRun?
    @ObservationIgnored fileprivate var whenEnded: ((BrewJob) -> Void)?
    @ObservationIgnored fileprivate var whenPasswordRequestChanges: ((BrewJob) -> Void)?
    @ObservationIgnored private var stoppedAt = BrewResult.StoppedAt.anyPoint
    @ObservationIgnored private var waitingForResult: [CheckedContinuation<BrewResult, Never>] = []

    init(
        title: String,
        command: BrewCommand,
        item: CatalogItem.ID?,
        isRoutine: Bool,
        runner: BrewRunner,
        retry: Retry?,
        quietLimit: Duration,
        now: @escaping @MainActor () -> SuspendingClock.Instant,
        decide: (@MainActor () async -> BrewCommand?)?,
        makeReport: (@MainActor (BrewResult) async -> JobReport)?
    ) {
        self.title = title
        self.command = command
        self.item = item
        self.isRoutine = isRoutine
        self.runner = runner
        self.retry = retry
        self.quietLimit = quietLimit
        self.now = now
        lastHeard = now()
        steps = BrewSteps(command, for: item)
        self.decide = decide
        self.makeReport = makeReport
    }

    /// Waits until it has ended. Can be asked for more than once, also afterwards.
    public func result() async -> BrewResult {
        if let outcome { return BrewResult(outcome: outcome, output: output, stoppedAt: stoppedAt) }
        return await withCheckedContinuation { waitingForResult.append($0) }
    }

    /// Hands over the password. It is wiped in any case, also if this isn't being asked any more.
    public func answer(_ request: PasswordRequest.ID, with secret: Secret) {
        guard passwordRequest?.id == request, let run else { return secret.erase() }
        run.answer(request, with: secret)
        setPasswordRequest(nil)
    }

    private func setPasswordRequest(_ request: PasswordRequest?) {
        // What was asked just before it was cancelled can still be on its way.
        let request = state == .running ? request : nil
        guard passwordRequest != request else { return }
        heardSomething()
        passwordRequest = request
        whenPasswordRequestChanges?(self)
    }

    private func heardSomething() {
        lastHeard = now()
        if quietTime != nil { quietTime = nil }
    }

    /// Only a change of step is one for whoever shows it.
    private func readSteps() {
        guard var latest = steps else { return }
        latest.read(output)
        if latest != steps { steps = latest }
    }

    /// Whole minutes once it takes that long, so nothing on screen has to be drawn again all the time.
    private func noteSilence() {
        guard passwordRequest == nil else { return heardSomething() }
        let silence = lastHeard.duration(to: now())
        guard silence >= quietLimit else { return }
        let step: Int64 = quietLimit < .seconds(60) ? 1 : 60
        let rounded = Duration.seconds(silence.components.seconds / step * step)
        if quietTime != rounded { quietTime = rounded }
    }

    fileprivate func start(updateInterval: Duration, passwords: PasswordHelper?) {
        state = .running
        heardSomething()
        guard let decide else { return launch(updateInterval: updateInterval, passwords: passwords) }
        self.decide = nil
        isDeciding = true
        deciding = Task {
            let listening = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: updateInterval)
                    if !Task.isCancelled { noteSilence() }
                }
            }
            let decided = await decide()
            listening.cancel()
            isDeciding = false
            deciding = nil
            // Also not if it was cancelled meanwhile, whatever was decided.
            guard state == .running, let decided else {
                wasLeftAlone = state == .running
                return end(BrewResult(outcome: .cancelled, output: BrewOutput()))
            }
            command = decided
            launch(updateInterval: updateInterval, passwords: passwords)
        }
    }

    private func launch(updateInterval: Duration, passwords: PasswordHelper?) {
        let run = if let passwords {
            runner.start(command, askingWith: passwords) { [weak self] request in
                // This way they arrive in the order in which they were sent.
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.setPasswordRequest(request) }
                }
            }
        } else {
            runner.start(command)
        }
        self.run = run
        heardSomething()

        let updates = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: updateInterval)
                guard !Task.isCancelled else { return }
                let latest = run.output
                if latest.revision != output.revision {
                    output = latest
                    readSteps()
                    heardSomething()
                } else {
                    noteSilence()
                }
                let isWaiting = run.isWaitingForAdministrator
                if isWaiting != isWaitingForAdministrator { isWaitingForAdministrator = isWaiting }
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
            setPasswordRequest(nil)
        case .stopping, .ended:
            break
        }
    }

    /// See `BrewRun.leaveAdministratorAlone()`.
    fileprivate func leaveAdministratorAlone() {
        run?.leaveAdministratorAlone()
    }

    /// After the handlers for its end, so the report can count on what they started.
    fileprivate func startReport() {
        guard let outcome, let makeReport else { return }
        self.makeReport = nil
        isReportComing = true
        Task {
            report = await makeReport(BrewResult(outcome: outcome, output: output, stoppedAt: stoppedAt))
            isReportComing = false
        }
    }

    fileprivate func end(_ result: BrewResult) {
        quietTime = nil
        output = result.output
        readSteps()
        stoppedAt = result.stoppedAt
        isWaitingForAdministrator = false
        state = .ended(result.outcome)
        run = nil
        setPasswordRequest(nil)
        whenPasswordRequestChanges = nil
        whenEnded?(self)
        whenEnded = nil
        waitingForResult.forEach { $0.resume(returning: result) }
        waitingForResult = []
    }
}
