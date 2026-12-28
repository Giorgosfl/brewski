import Darwin
import Foundation
import Synchronization

/// A command that was started. It keeps going when nobody holds on to this.
public final class BrewRun: Sendable {
    private struct State {
        var assembler = OutputAssembler()
        var data = Data()
        var isDataCutShort = false
        var result: BrewResult?
        var waiting: [CheckedContinuation<BrewResult, Never>] = []
    }

    private let state = Mutex(State())
    private let supervisor: Supervisor

    init(
        runner: BrewRunner, command: BrewCommand, dataLimit: Int?,
        passwords: PasswordHelper? = nil, onRequest: (@Sendable (PasswordRequest?) -> Void)? = nil
    ) {
        supervisor = Supervisor(
            runner: runner, command: command, separatesErrors: dataLimit != nil, passwords: passwords, onRequest: onRequest)
        supervisor.start(
            onOutput: { [self] bytes, isError in
                state.withLock { state in
                    if let dataLimit, !isError {
                        let room = dataLimit - state.data.count
                        state.data.append(contentsOf: bytes.prefix(room))
                        if bytes.count > room { state.isDataCutShort = true }
                    } else {
                        state.assembler.append(bytes)
                    }
                }
            },
            onEnd: { [self] outcome, stoppedAt in
                let (result, waiting) = state.withLock { state in
                    state.assembler.finish()
                    let result = BrewResult(outcome: outcome, output: state.assembler.snapshot, stoppedAt: stoppedAt)
                    state.result = result
                    defer { state.waiting = [] }
                    return (result, state.waiting)
                }
                waiting.forEach { $0.resume(returning: result) }
            }
        )
    }

    /// What it has printed until now.
    public var output: BrewOutput {
        state.withLock { $0.assembler.snapshot }
    }

    var data: (Data, isCutShort: Bool) {
        state.withLock { ($0.data, $0.isDataCutShort) }
    }

    /// Asks `brew` to stop the way Ctrl-C does, so it can tidy up. Whatever is still running
    /// after a while is ended by force. Returns immediately; `result()` tells when it is over.
    public func cancel() {
        supervisor.stop()
    }

    /// Whether everything has stopped but a step that runs as administrator. That can't be stopped, so
    /// it isn't over until that is done.
    var isWaitingForAdministrator: Bool { supervisor.isWaitingForAdministrator.withLock(\.self) }

    /// No longer waits for such a step. For quitting, which shouldn't take as long as an installer.
    func leaveAdministratorAlone() {
        supervisor.leaveAdministratorAlone()
    }

    /// Hands over the password that was asked for. It is wiped in any case.
    func answer(_ request: PasswordRequest.ID, with secret: Secret) {
        supervisor.answer(request, with: secret)
    }

    /// Waits for the end. Can be asked for more than once.
    public func result() async -> BrewResult {
        await withCheckedContinuation { continuation in
            let result = state.withLock { state in
                if state.result == nil { state.waiting.append(continuation) }
                return state.result
            }
            if let result { continuation.resume(returning: result) }
        }
    }
}

/// Starts the program, passes on its output, notices its end and stops it when asked.
/// All of it happens on `queue`, which is what makes this safe to share.
private final class Supervisor: @unchecked Sendable {
    typealias OutputHandler = @Sendable (_ bytes: UnsafeRawBufferPointer, _ isError: Bool) -> Void
    typealias EndHandler = @Sendable (BrewOutcome, BrewResult.StoppedAt) -> Void

    private enum Phase {
        case notStarted
        case running
        /// It ended by itself. The last of its output may still be on its way.
        case draining
        case askedToStop(since: ContinuousClock.Instant)
        case toldToStop(since: ContinuousClock.Instant)
        case forced(since: ContinuousClock.Instant)
        case ended
    }

    /// How long to wait for the last output when a process left behind keeps the pipe open.
    private static let drainTime = DispatchTimeInterval.milliseconds(500)
    /// When even force doesn't work, because the process belongs to someone else.
    private static let giveUpTime = Duration.seconds(3)

    private let runner: BrewRunner
    private let command: BrewCommand
    private let separatesErrors: Bool
    private let passwords: PasswordHelper?
    private let onRequest: (@Sendable (PasswordRequest?) -> Void)?
    let isWaitingForAdministrator = Mutex(false)
    private let queue = DispatchQueue(label: "brewski.brew", qos: .userInitiated)

    private var phase = Phase.notStarted
    private var isCancelled = false
    private var child: ChildProcess?
    private var family = ProcessFamily(leader: 0)
    private var readers: [Int32: any DispatchSourceRead] = [:]
    private var exitWatcher: (any DispatchSourceProcess)?
    private var stopTimer: (any DispatchSourceTimer)?
    /// Keeps the Mac from going to sleep by itself halfway, and the app from being slowed down.
    private var activity: (any NSObjectProtocol)?
    private var onOutput: OutputHandler?
    private var onEnd: EndHandler?
    /// Only there while the command runs and nobody cancelled it.
    private var desk: PasswordDesk?
    private var stoppedAt = BrewResult.StoppedAt.anyPoint
    private var leavesAdministratorAlone = false

    init(
        runner: BrewRunner, command: BrewCommand, separatesErrors: Bool,
        passwords: PasswordHelper?, onRequest: (@Sendable (PasswordRequest?) -> Void)?
    ) {
        self.passwords = passwords
        self.onRequest = onRequest
        self.runner = runner
        self.command = command
        self.separatesErrors = separatesErrors
    }

    func start(onOutput: @escaping OutputHandler, onEnd: @escaping EndHandler) {
        queue.async { [self] in
            self.onOutput = onOutput
            self.onEnd = onEnd
            launch()
        }
    }

    func stop() {
        queue.async { [self] in
            guard !isCancelled else { return }
            isCancelled = true
            // Whatever happens next, nobody is asked for a password any more.
            defer { closeDesk() }
            // If it just ended by itself, that is what gets reported.
            guard case .running = phase, let child, !child.hasExited else { return }
            if desk?.hasOpenQuestion == true { stoppedAt = .password }
            // Before the desk closes, so Homebrew stops and doesn't take it for something that went wrong.
            askToStop(child)
        }
    }

    func answer(_ request: PasswordRequest.ID, with secret: Secret) {
        queue.async { [self] in
            if let desk { desk.answer(request, with: secret) } else { secret.erase() }
        }
    }

    func leaveAdministratorAlone() {
        queue.async { [self] in leavesAdministratorAlone = true }
    }

    // MARK: Running

    private func launch() {
        guard !isCancelled else { return end(.cancelled) }
        openDesk()
        let child: ChildProcess
        do {
            child = try ChildProcess(
                executable: runner.executable,
                arguments: command.arguments,
                environment: command.fullEnvironment(for: runner.executable, passwordProgram: desk?.program),
                separatesErrors: separatesErrors
            )
        } catch {
            return end(.couldNotStart(message: error.message))
        }
        self.child = child
        phase = .running
        desk?.serve(child.pid)
        stayAwake(true)
        watch(child.output, isError: false)
        if let errors = child.separateErrors { watch(errors, isError: true) }

        let watcher = DispatchSource.makeProcessSource(identifier: child.pid, eventMask: .exit, queue: queue)
        watcher.setEventHandler { [self] in checkForExit(isAnnounced: true) }
        // It may have ended before the watcher was ready.
        watcher.setRegistrationHandler { [self] in checkForExit(isAnnounced: false) }
        exitWatcher = watcher
        watcher.activate()
    }

    private func stayAwake(_ isNeeded: Bool) {
        if isNeeded, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Running Homebrew")
        } else if !isNeeded, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }

    /// If that doesn't work the command runs without it, and says so once it needs the password.
    private func openDesk() {
        guard let passwords else { return }
        desk = try? PasswordDesk(helper: passwords, queue: queue) { [self] request in
            // Nothing happens until someone comes back to type it, so the Mac may sleep in the meantime.
            stayAwake(request == nil)
            onRequest?(request)
        }
    }

    private func closeDesk() {
        desk?.close()
        desk = nil
    }

    private func watch(_ file: Int32, isError: Bool) {
        let reader = DispatchSource.makeReadSource(fileDescriptor: file, queue: queue)
        reader.setEventHandler { [self] in
            // One piece at a time, so a flood of output can't hold up stopping.
            if read(file, isError: isError) == .atEnd { stopReading(file) }
        }
        reader.setCancelHandler { close(file) }
        readers[file] = reader
        reader.activate()
    }

    private enum ReadOutcome { case gotSome, nothingNow, atEnd }

    private func read(_ file: Int32, isError: Bool) -> ReadOutcome {
        withUnsafeTemporaryAllocation(byteCount: 65_536, alignment: 1) { buffer in
            let count = Darwin.read(file, buffer.baseAddress, buffer.count)
            if count > 0 {
                onOutput?(UnsafeRawBufferPointer(rebasing: buffer[..<count]), isError)
                return .gotSome
            }
            return count == -1 && (errno == EAGAIN || errno == EINTR) ? .nothingNow : .atEnd
        }
    }

    private func stopReading(_ file: Int32) {
        readers.removeValue(forKey: file)?.cancel()
        if readers.isEmpty, case .draining = phase { finish() }
    }

    private func checkForExit(isAnnounced: Bool) {
        guard case .running = phase, let child else { return }
        guard child.hasExited else {
            // macOS announces the end slightly before the exit code can be read, and only once.
            if isAnnounced {
                queue.asyncAfter(deadline: .now() + .milliseconds(1)) { [self] in checkForExit(isAnnounced: true) }
            }
            return
        }
        phase = .draining
        if readers.isEmpty { return finish() }
        // Normally the pipe closes right away. A helper that `brew` left running on purpose can
        // keep it open for as long as it likes, and that is no reason to keep people waiting.
        queue.asyncAfter(deadline: .now() + Self.drainTime) { [self] in
            if case .draining = phase { finish() }
        }
    }

    // MARK: Stopping

    private func askToStop(_ child: ChildProcess) {
        phase = .askedToStop(since: .now)
        family = ProcessFamily(leader: child.pid, pretendSudo: passwords.map(\.sudo).flatMap { $0.isAdministrator ? nil : $0 })
        family.refresh()
        // What Ctrl-C does. It is the only signal Homebrew holds back while it is halfway through
        // something, and it passes it on to the helpers it gave a group of their own.
        kill(-child.pid, SIGINT)
        family.inOtherSessions.forEach { kill($0, SIGINT) }

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(50))
        timer.setEventHandler { [self] in continueStopping(child) }
        stopTimer = timer
        timer.activate()
    }

    private func continueStopping(_ child: ChildProcess) {
        family.refresh()
        let hasExited = child.hasExited
        let remaining = family.others + (hasExited ? [] : [child.pid])
        // An installer, for example. It goes on by itself, and nothing else may start before it is done.
        let isAdministratorBusy = family.hasAdministratorStep && !leavesAdministratorAlone
        if remaining.isEmpty, !family.hasAdministrators || leavesAdministratorAlone { return finish() }
        isWaitingForAdministrator.withLock { $0 = remaining.isEmpty && isAdministratorBusy }
        // Not if it only asked for the password: without one nothing was done.
        if hasExited, family.hasAdministratorStep, stoppedAt == .anyPoint { stoppedAt = .administratorStep }

        switch phase {
        case .askedToStop(let since):
            // Once `brew` itself is gone, nothing is left to tidy up after its helpers.
            if hasExited || since.duration(to: .now) >= runner.politeWait {
                remaining.forEach { kill($0, SIGTERM) }
                phase = .toldToStop(since: .now)
            }
        case .toldToStop(let since):
            if since.duration(to: .now) >= runner.firmWait {
                remaining.forEach { kill($0, SIGKILL) }
                phase = .forced(since: .now)
            }
        case .forced(let since):
            remaining.forEach { kill($0, SIGKILL) }
            if hasExited, !isAdministratorBusy, since.duration(to: .now) >= Self.giveUpTime { finish() }
        case .notStarted, .running, .draining, .ended:
            break
        }
    }

    // MARK: Ending

    private func finish() {
        guard let child else { return }
        // Whatever is still in the pipes. Limited, in case something keeps writing.
        for file in readers.keys {
            var pieces = 0
            while pieces < 64, read(file, isError: file == child.separateErrors) == .gotSome { pieces += 1 }
        }
        let wasAskedToStop = if case .draining = phase { false } else { true }
        let code = child.reap()
        // Also after being asked to stop: 0 means it got everything done.
        end(code == 0 ? .succeeded : wasAskedToStop ? .cancelled : .failed(exitCode: code))
    }

    private func end(_ outcome: BrewOutcome) {
        phase = .ended
        closeDesk()
        stopTimer?.cancel()
        exitWatcher?.cancel()
        readers.values.forEach { $0.cancel() }
        stayAwake(false)
        let onEnd = onEnd
        // The handlers and sources hold on to this object, and this object to them.
        (stopTimer, exitWatcher, readers, onOutput, self.onEnd) = (nil, nil, [:], nil, nil)
        onEnd?(outcome, stoppedAt)
    }
}
