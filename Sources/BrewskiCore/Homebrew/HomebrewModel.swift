import Foundation
import Observation

/// Whether Homebrew is on this Mac, where, and whether it can be used. The app has one, made in `AppDelegate`.
///
/// It looks again by itself after every job, and whenever `lookAgain()` says that is a good moment.
@MainActor
@Observable
public final class HomebrewModel {
    /// `nil` until the first check finishes.
    public private(set) var status: BrewStatus?
    /// Only while someone waits for it. Checks that Brewski does by itself don't show.
    public private(set) var isChecking = false
    /// The `brew` someone chose. `nil` when Brewski finds it by itself. Remembered.
    public private(set) var chosen: URL?
    /// Why the last choice wasn't used. Everything then stayed as it was.
    public private(set) var refusal: HomebrewRefusal?

    /// Runs commands with the Homebrew that was found. `nil` when there is none that can be used.
    public var runner: BrewRunner? {
        if case .found(let installation) = status { BrewRunner(executable: installation.executable) } else { nil }
    }

    /// The same for Homebrew's check of itself, which is most useful when it doesn't work. Not for
    /// something that may not be Homebrew at all.
    public var runnerForCheckingItself: BrewRunner? {
        switch status {
        case .found(let installation): BrewRunner(executable: installation.executable)
        case .notWorking(let executable, .noAnswer), .notWorking(let executable, .error),
             .notWorking(let executable, .tooOld): BrewRunner(executable: executable)
        case .notWorking, .missing, nil: nil
        }
    }

    @ObservationIgnored private let locator: BrewLocator
    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key: String
    @ObservationIgnored private let secondThought: Duration
    @ObservationIgnored private var newest: Task<Void, Never>?
    /// The newest check, as long as it hasn't started.
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var watcherCount = 0

    /// - Parameters:
    ///   - locator: Where to look when nobody chose a place.
    ///   - key: Under what the choice is remembered.
    public convenience init(locator: BrewLocator, queue: BrewQueue, key: String = "chosenHomebrew") {
        self.init(locator: locator, queue: queue, defaults: .standard, key: key)
    }

    /// - Parameter secondThought: How long to wait before believing that a Homebrew that worked is broken.
    init(
        locator: BrewLocator, queue: BrewQueue, defaults: UserDefaults, key: String = "chosenHomebrew",
        secondThought: Duration = .seconds(2)
    ) {
        self.locator = locator
        self.queue = queue
        self.defaults = defaults
        self.key = key
        self.secondThought = secondThought
        // Someone may have changed the settings by hand. Nothing with another name is ever run.
        chosen = (defaults.object(forKey: key) as? String)
            .flatMap { $0.hasPrefix("/") ? URL(filePath: $0) : nil }
            .flatMap { $0.lastPathComponent == "brew" ? $0 : nil }
        // It may have updated itself, or be gone.
        queue.whenJobEnds { [weak self] _ in self?.lookAgain() }
    }

    // MARK: Looking

    /// Looks for Homebrew, and returns once that is done. For the start and for when someone asks for it.
    public func refresh() async {
        watcherCount += 1
        isChecking = true
        await startCheck().value
        watcherCount -= 1
        if watcherCount == 0 { isChecking = false }
    }

    /// For moments at which something may have changed, for example when someone comes back to Brewski.
    /// Nothing on screen changes unless something did. Not while a job runs: Homebrew can be replacing
    /// its own files then, and there is another look after it.
    public func lookAgain() {
        guard !queue.isBusy else { return }
        startCheck()
    }

    /// Calling it often is fine: at most one check runs and one waits.
    @discardableResult
    private func startCheck() -> Task<Void, Never> {
        if let waiting { return waiting }
        let previous = newest
        let task = Task {
            await previous?.value
            waiting = nil
            await check()
        }
        waiting = task
        newest = task
        return task
    }

    private func check() async {
        let place = chosen
        let locator = place.map(locator.only) ?? locator
        var latest = await locator.status()
        // A `brew update` in a terminal replaces files, and for a moment nothing works then.
        if status?.isFound == true, !latest.isFound {
            try? await Task.sleep(for: secondThought)
            latest = await locator.status()
        }
        // Another place was chosen meanwhile. The check for that one follows.
        guard place == chosen else { return }
        if latest != status { status = latest }
    }

    // MARK: Choosing

    /// Uses the Homebrew in this folder from now on, if it really is one. **This runs what was chosen**, so
    /// someone has to know that beforehand: `HomebrewPlaceWording.warning` says so.
    /// - Returns: Whether it is used. If not, `refusal` says why.
    @discardableResult
    public func choose(_ place: URL) async -> Bool {
        refusal = nil
        do throws(HomebrewRefusal) {
            guard !queue.isBusy else { throw .busy }
            let program = try HomebrewChoice.program(in: place)
            watcherCount += 1
            isChecking = true
            defer {
                watcherCount -= 1
                if watcherCount == 0 { isChecking = false }
            }
            switch await locator.only(program).status() {
            // One that is too old is Homebrew too. What to do about that is said as for any other.
            case .found, .notWorking(_, .tooOld): break
            case .notWorking(_, let trouble): throw .notHomebrew(program, trouble)
            case .missing: throw .nothingThere(place)
            }
            await use(program)
            return true
        } catch {
            refusal = error
            return false
        }
    }

    /// Forgets the choice, and looks in the usual places again.
    public func findAutomatically() async {
        refusal = nil
        guard chosen != nil else { return await refresh() }
        guard !queue.isBusy else { return refusal = .busy }
        await use(nil)
    }

    public func forgetRefusal() { refusal = nil }

    private func use(_ program: URL?) async {
        chosen = program
        if let program { defaults.set(program.path, forKey: key) } else { defaults.removeObject(forKey: key) }
        await refresh()
    }
}
