/// The two things that can be cleaned up. Each has its own preview, question and job.
public enum CleanupKind: Hashable, Sendable, CaseIterable {
    /// Command-line tools that came along with something that is gone or doesn't need them any more.
    case tools
    /// Old versions, old downloads and other files.
    case files
}

/// Everything that would go, as found out beforehand.
public struct CleanupPlan: Hashable, Sendable {
    public let kind: CleanupKind
    /// Sorted by kind, the biggest first.
    public let leftovers: [Leftover]
    /// About how much space it frees. `nil` when nobody knows.
    public let bytes: Int64?
    /// Downloads that Homebrew removes without saying so in its preview. They are in `leftovers` too.
    public let unmentionedCount: Int
    /// Brewski couldn't find out whether there are any of those.
    public let mayHaveUnmentioned: Bool
    /// Names of tools of which an older version stays.
    public let withOlderVersions: [String]

    public var isEmpty: Bool { leftovers.isEmpty }

    init(
        kind: CleanupKind, leftovers: [Leftover], bytes: Int64?, unmentionedCount: Int = 0,
        mayHaveUnmentioned: Bool = false, withOlderVersions: [String] = []
    ) {
        self.kind = kind
        self.leftovers = leftovers.sorted {
            ($0.kind, -($0.bytes ?? 0), $0.title, $0.id) < ($1.kind, -($1.bytes ?? 0), $1.title, $1.id)
        }
        self.bytes = bytes
        self.unmentionedCount = unmentionedCount
        self.mayHaveUnmentioned = mayHaveUnmentioned
        self.withOlderVersions = withOlderVersions
    }

    /// Whether this would take anything that isn't in the other plan: something new, or more of the
    /// same. What isn't there any more is no reason to ask again.
    func goesFurther(than confirmed: CleanupPlan) -> Bool {
        let known = Dictionary(confirmed.leftovers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return mayHaveUnmentioned && !confirmed.mayHaveUnmentioned || leftovers.contains { new in
            guard let old = known[new.id], old.extent == new.extent else { return true }
            func isMore<Number: Comparable>(_ new: Number?, _ old: Number?) -> Bool {
                if let new, let old { new > old } else { false }
            }
            return isMore(new.bytes, old.bytes) || isMore(new.fileCount, old.fileCount)
        }
    }
}

/// What came of finding out what would go.
public enum CleanupAnswer: Sendable {
    /// The only one that can be confirmed, unless it is empty.
    /// - Parameters:
    ///   - words: Homebrew's whole answer.
    ///   - warnings: Only its warnings, if there are any.
    case plan(CleanupPlan, words: BrewOutput, warnings: BrewOutput)
    /// Brewski can't tell what would go, so it can't ask whether that is all right either.
    case unclear(BrewOutput)
    case failed(JobReport, BrewOutput)

    public var plan: CleanupPlan? { if case .plan(let plan, _, _) = self { plan } else { nil } }

    /// Reads one of the previews.
    fileprivate init(_ reading: BrewReading, plan: ([String]) async -> CleanupPlan?) async {
        let answer = reading.lines
        let words = BrewOutput(lines: (reading.messages.lines + answer).trimmed)
        switch reading.outcome {
        case .couldNotStart(let message):
            self = .failed(JobReport("Homebrew couldn't be started: \(message)."), words)
        case .failed, .cancelled:
            self = .failed(BrewProblem(in: words).map(JobReport.init) ?? JobReport(words.quote), words)
        case .succeeded:
            if !reading.isCutShort, let plan = await plan(answer) {
                self = .plan(plan, words: words, warnings: BrewOutput(lines: reading.messages.lines.trimmed))
            } else {
                self = .unclear(words)
            }
        }
    }

    /// Asks Homebrew what would go now. Changes nothing.
    /// - Parameter installed: To say more about the tools than their names.
    @concurrent static func look(_ kind: CleanupKind, _ runner: BrewRunner, installed: InstalledContents?) async -> CleanupAnswer {
        switch kind {
        case .tools:
            await CleanupAnswer(runner.read(.unneededTools)) { lines in
                guard let names = UnneededTools(lines)?.names else { return nil }
                return await CleanupPlan(
                    unneeded: names, sizes: names.isEmpty ? [:] : sizes(of: names, runner), installed: installed)
            }
        case .files:
            await CleanupAnswer(runner.read(.cleanUp(dryRun: true))) { lines in
                guard let dryRun = CleanupDryRun(lines) else { return nil }
                let folder = await downloadFolder(runner)
                let unmentioned = if let folder { try? await ForgottenDownloads.find(in: folder) } else { [Leftover]?.none }
                return CleanupPlan(dryRun, unmentioned: unmentioned, downloadFolder: folder)
            }
        }
    }

    private static func downloadFolder(_ runner: BrewRunner) async -> String? {
        let reading = await runner.read(.downloadFolder)
        let lines = reading.lines.trimmed
        return reading.outcome == .succeeded && lines.count == 1 && lines[0].hasPrefix("/") ? lines[0] : nil
    }

    /// Without what Homebrew couldn't tell. Nothing depends on these.
    private static func sizes(of names: [String], _ runner: BrewRunner) async -> [String: Int64] {
        let reading = await runner.read(.sizes(ofTools: names))
        guard reading.outcome == .succeeded else { return [:] }
        return reading.lines.reduce(into: [:]) { sizes, line in
            if let match = line.wholeMatch(of: /(\S+)\s+([0-9.]+)([KMG]?B)\s*/), names.contains(String(match.1)) {
                sizes[String(match.1)] = BrewSize.bytes(match.2, match.3)
            }
        }
    }
}

extension CleanupPlan {
    /// - Parameter unmentioned: Downloads that go too without Homebrew saying so. `nil` if that isn't known.
    init(_ dryRun: CleanupDryRun, unmentioned: [Leftover]?, downloadFolder: String?) {
        let mentioned = dryRun.entries.map { entry in
            Leftover(
                path: entry.path, note: entry.note, fileCount: entry.fileCount, bytes: entry.bytes, extent: entry.extent,
                target: ForgottenDownloads.destination(of: entry.path).flatMap { $0.contains("/downloads/") ? $0 : nil },
                downloadFolder: downloadFolder)
        }
        let paths = Set(mentioned.map(\.id))
        let others = (unmentioned ?? []).filter { !paths.contains($0.id) }
        self.init(
            kind: .files,
            leftovers: mentioned + others,
            bytes: dryRun.bytes + others.compactMap(\.bytes).reduce(0, +),
            unmentionedCount: others.count,
            mayHaveUnmentioned: unmentioned == nil)
    }

    init(unneeded: [String], sizes: [String: Int64], installed: InstalledContents?) {
        // Homebrew doesn't count what it can't load, because its source isn't approved.
        let names = unneeded.filter { installed?.unseenDependents(of: .init(kind: .commandLineTool, token: $0)).isEmpty != false }
        var older: [String] = []
        let tools = names.map { name in
            let part = ChangePart(name: name, kind: .commandLineTool, in: installed)
            // Homebrew uninstalls one version at a time, but the size it gives is that of all of them.
            let hasOlder = (installed?.item(named: name, kind: .commandLineTool)?.versions.count ?? 1) > 1
            if hasOlder { older.append(part.displayName) }
            return Leftover(
                id: name, kind: .tool, title: part.displayName, detail: part.item?.summary, version: part.version,
                bytes: hasOlder ? nil : sizes[name], extent: .installedTool)
        }
        let known = tools.compactMap(\.bytes)
        self.init(
            kind: .tools, leftovers: tools, bytes: known.count == tools.count ? known.reduce(0, +) : nil,
            withOlderVersions: older)
    }
}

extension ChangePart {
    fileprivate init(name: String, kind: CatalogItem.Kind, in installed: InstalledContents?) {
        let found = installed?.item(named: name, kind: kind)
        self.init(name: name, kind: kind, item: found?.item, version: found?.version)
    }
}
