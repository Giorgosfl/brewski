import Foundation
import Observation

/// Which installed things have known security problems. The app has one, made in `AppDelegate`.
///
/// Scanning tells an online database what is installed, so nothing here starts that by itself: only
/// `scan()` does, and only the person may cause that. It changes nothing, so it doesn't go in the queue.
@MainActor
@Observable
public final class SecurityStore {
    public enum Activity: Hashable, Sendable {
        case scanning
        /// Stop was pressed, and `brew` is tidying up.
        case stopping
    }

    /// `nil` when nothing is going on.
    public private(set) var activity: Activity?
    /// Set while the last scan failed. The result of the last one that worked is still in `report`.
    public private(set) var problem: Trouble?
    /// The last scan that worked. Remembered.
    private var lastScan: SecurityScan?

    @ObservationIgnored private let queue: BrewQueue
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let updates: UpdateStore
    @ObservationIgnored private let saved: SavedSecurityScan
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let runner: @MainActor () -> BrewRunner?
    @ObservationIgnored private var scanning: Task<Void, Never>?
    /// What something was done to since the scan began.
    @ObservationIgnored private var touched: Set<CatalogItem.ID> = []
    @ObservationIgnored private var lastReport: (scan: SecurityScan, contents: InstalledContents, report: SecurityReport)?

    /// - Parameters:
    ///   - folder: Where to remember the last result.
    ///   - runner: The Homebrew to ask, or `nil` while there is none.
    public convenience init(
        queue: BrewQueue,
        installed: InstalledStore,
        updates: UpdateStore,
        folder: URL = SecurityStore.standardFolder,
        runner: @escaping @MainActor () -> BrewRunner?
    ) {
        self.init(queue: queue, installed: installed, updates: updates, folder: folder, now: { Date() }, runner: runner)
    }

    init(
        queue: BrewQueue,
        installed: InstalledStore,
        updates: UpdateStore,
        folder: URL,
        now: @escaping () -> Date,
        runner: @escaping @MainActor () -> BrewRunner?
    ) {
        self.queue = queue
        self.installed = installed
        self.updates = updates
        self.now = now
        self.runner = runner
        saved = SavedSecurityScan(file: folder.appending(path: "security.json"))
        lastScan = saved.read()
        queue.whenJobEnds { [weak self] job in
            if let self, let item = job.item { touched.insert(item) }
        }
    }

    /// Beside the copies of the catalog.
    public nonisolated static var standardFolder: URL {
        URL.brewskiCaches.appending(path: "Security")
    }

    // MARK: What is known

    /// The last scan that worked, matched against what is installed now. `nil` if there was none, or
    /// what is installed isn't known yet.
    public var report: SecurityReport? {
        guard let lastScan, let contents = installed.contents else { return nil }
        // Every row asks. Quick when nothing changed, because both are then the same in memory.
        if let lastReport, lastReport.scan == lastScan, lastReport.contents == contents { return lastReport.report }
        let report = SecurityReport(lastScan, contents)
        lastReport = (lastScan, contents, report)
        return report
    }

    /// When the last scan ran that worked. `nil` if there never was one.
    public var lastScanned: Date? { lastScan?.date }

    /// Whether an update takes this problem away.
    public func fix(for vulnerability: Vulnerability, of problem: SecurityReport.Problem) -> SecurityFix {
        SecurityFix(vulnerability, of: problem, update: updates.item(problem.id), areUpdatesKnown: updates.areKnown)
    }

    public func fixes(for problem: SecurityReport.Problem) -> [SecurityFix] {
        let update = updates.item(problem.id), areKnown = updates.areKnown
        return problem.vulnerabilities.map { SecurityFix($0, of: problem, update: update, areUpdatesKnown: areKnown) }
    }

    /// Whether an update takes all of the problem away, for certain.
    public func isSolvedByUpdate(_ problem: SecurityReport.Problem) -> Bool {
        let fixes = fixes(for: problem)
        return !fixes.isEmpty && fixes.allSatisfy { if case .available = $0 { true } else { false } }
    }

    /// How bad the worst problem is that an update takes away for certain. `nil` if there is none, and also
    /// if nobody scanned: that isn't the same as fine.
    public func severityFixed(byUpdating id: CatalogItem.ID) -> Vulnerability.Severity? {
        guard let problem = report?.problem(of: id) else { return nil }
        // Worst first.
        return zip(problem.vulnerabilities, fixes(for: problem))
            .first { if case .available = $0.1 { true } else { false } }?.0.severity
    }

    /// The worst of those of all updates, without what is held.
    public var worstFixedByUpdates: Vulnerability.Severity? {
        report?.problems.filter { updates.item($0.id)?.isHeld == false }
            .compactMap { severityFixed(byUpdating: $0.id) }.max()
    }

    // MARK: Scanning

    public var canScan: Bool { activity == nil && runner() != nil }

    /// Has Homebrew look up what is installed in the online database. Only for when someone asked for it.
    ///
    /// Changes can go on in the meantime. What is installed is read before and after, and what isn't the
    /// same both times counts as not checked: there is no telling which version Homebrew looked at.
    public func scan() {
        guard canScan, let runner = runner() else { return }
        activity = .scanning
        scanning = Task {
            let outcome = await result(from: runner)
            // Someone who stops it doesn't want to hear that it failed.
            if !Task.isCancelled {
                switch outcome {
                case .success(let scan):
                    lastScan = scan
                    problem = nil
                    // If that doesn't work it is forgotten at the next start, which is no reason to hide it now.
                    try? saved.write(scan)
                case .failure(let failure):
                    problem = failure
                }
            }
            activity = nil
            scanning = nil
        }
    }

    /// Leaves everything as it was before the scan began.
    public func stop() {
        guard activity == .scanning else { return }
        activity = .stopping
        scanning?.cancel()
    }

    /// For quitting: stops, and returns when nothing runs any more.
    public func close() async {
        stop()
        await scanning?.value
    }

    private func result(from runner: BrewRunner) async -> Result<SecurityScan, Trouble> {
        // Getting the newest list replaces files that the scan reads. That can take long, so this doesn't
        // simply wait for its end: stopping has to work at once.
        while queue.jobs.contains(where: { $0.isRoutine && $0.outcome == nil }), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        await installed.refresh()
        guard !Task.isCancelled, installed.problem == nil, let before = installed.contents else { return .failure(.installedUnknown(installed.problem)) }
        touched = Set([queue.current?.item].compactMap(\.self))

        let reading = await runner.read(.vulnerabilities)
        guard !Task.isCancelled else { return .failure(Trouble(scan: reading)) }
        guard let answer = SecurityAnswer(reading) else { return .failure(Trouble(scan: reading)) }

        let date = now()
        if let current = queue.current?.item { touched.insert(current) }
        await installed.refresh()
        guard installed.problem == nil, let after = installed.contents else { return .failure(.installedUnknown(installed.problem)) }
        return .success(SecurityScan(answer, date: date, before: before, after: after, touched: touched))
    }
}

extension Trouble {
    /// Why a scan gave no result.
    fileprivate init(scan reading: BrewReading) {
        let words = reading.messages
        func says(_ text: String) -> Bool { words.lines.contains { $0.contains(text) } }
        guard case .failed = reading.outcome else {
            // It says that it went well, but this can't be read.
            self = reading.outcome == .succeeded ? .scanMakesNoSense(words) : Trouble(reading)
            return
        }
        if says("OSV API") {
            // It is about another server than the one downloads come from.
            switch BrewProblem(in: words) {
            case .noConnection?, .connectionDropped?:
                self.init(
                    JobReport("Homebrew couldn't reach the online database.", advice: "Check your internet connection, then try again."),
                    words)
            case let problem? where problem == .connectionNotTrusted || problem == .proxy:
                self.init(JobReport(problem), words)
            default:
                self.init(JobReport("The online database gave no usable answer.", advice: "Try again later."), words)
            }
        } else if says("Unknown command") {
            self.init(
                JobReport(
                    "Homebrew on this Mac is too old for this check.", advice: "Check for updates first, then try again.",
                    remedy: .checkForUpdates),
                words)
        } else if BrewProblem(in: words) == nil, words.mainError == nil || !reading.data.isEmpty {
            self = .scanMakesNoSense(words)
        } else {
            self.init(reading)
        }
    }

    private static func scanMakesNoSense(_ words: BrewOutput) -> Trouble {
        Trouble(JobReport("Homebrew's answer was incomplete, or makes no sense to Brewski.", advice: "Try again later."), words)
    }

    /// - Parameter problem: With reading what is installed.
    fileprivate static func installedUnknown(_ problem: Trouble?) -> Trouble {
        Trouble(
            JobReport(
                "Brewski couldn't see what is installed, so there is nothing to compare the result with."
                    + (problem.map { " \($0.report.message)" } ?? ""),
                advice: problem?.report.advice ?? askAgain, remedy: problem?.report.remedy),
            problem?.words ?? BrewOutput())
    }
}

extension SecurityFix {
    init(_ vulnerability: Vulnerability, of problem: SecurityReport.Problem, update: OutdatedItem?, areUpdatesKnown: Bool) {
        let fixed = FixedVersions(vulnerability.fixedIn)
        if let update {
            // It was found for a newer version than the one that is here, so updating may well not help.
            let fix = problem.isAboutNewest ? nil : fixed.fix(from: problem.installed.version, to: update.newVersion)
            self = fix.map { .available(newVersion: update.newVersion, fixedIn: $0.description) }
                ?? .unclear(newVersion: update.newVersion)
        } else {
            self = areUpdatesKnown ? .notYet(fixedIn: fixed.versions.map(\.description)) : .unknown
        }
    }
}

extension BrewCommand {
    /// Looks up all installed command-line tools in the online database. Changes nothing.
    ///
    /// Don't add options that leave something out, such as `--severity` or `--fix-available`.
    static let vulnerabilities = BrewCommand(["vulns", "--json"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
}
