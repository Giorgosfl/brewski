/// Everything that goes when an item is uninstalled, as found out beforehand.
public struct UninstallPlan: Hashable, Sendable {
    /// The version that goes, as Homebrew writes it.
    public let version: String?
    /// Versions of the item that stay. Homebrew takes away one at a time.
    public let stayingVersions: [String]
    /// Extras that nothing needs any more. Also those that nothing needed before.
    public let extras: [ChangePart]
    /// Names of extras of which an older version stays.
    public let extrasWithOlderVersions: [String]
    public let contents: Contents

    /// What is known about the files that go.
    public enum Contents: Hashable, Sendable {
        /// The item is a folder of Homebrew's own, with links to it.
        case tool
        case app(AppRecord)
        /// It is an app, but nothing could be found out about it.
        case unknownApp
    }

    public var record: AppRecord? { if case .app(let record) = contents { record } else { nil } }

    /// To look whether it is open.
    /// - Parameter name: Of the item.
    public func appUses(of name: String) -> [AppUse] {
        record.map { [$0.use(of: name, isUpdate: false)] } ?? []
    }

    /// Whether there is anything to choose about settings and data.
    public var canDeleteData: Bool { record?.dataSteps.isEmpty == false }

    /// Everything Homebrew does besides removing the parts of the app itself.
    public func steps(deletingData: Bool) -> [RemovalStep] {
        (record?.steps ?? []) + (deletingData ? record?.dataSteps ?? [] : [])
    }
}

/// What came of finding out beforehand.
public enum UninstallAnswer: Sendable {
    /// The only one that can be confirmed.
    /// - Parameters:
    ///   - words: Homebrew's whole answer.
    ///   - warnings: Only its warnings, if there are any.
    case plan(UninstallPlan, words: BrewOutput, warnings: BrewOutput)
    /// Something that is installed needs it.
    case needed(by: [ChangePart], BrewOutput)
    /// Brewski can't tell what would go, so it can't ask whether that is all right either.
    case unclear(BrewOutput)
    case failed(JobReport, BrewOutput)

    public var plan: UninstallPlan? { if case .plan(let plan, _, _) = self { plan } else { nil } }

    /// - Parameters:
    ///   - record: For apps, if there is one.
    ///   - installed: To find names from Homebrew's answer in.
    init(_ reading: BrewReading, for item: InstalledItem, record: AppRecord?, installed: InstalledContents?) {
        let answer = reading.lines
        let words = BrewOutput(lines: (reading.messages.lines + answer).trimmed)

        if case .couldNotStart(let message) = reading.outcome {
            self = .failed(JobReport("Homebrew couldn't be started: \(message)."), words)
            return
        }
        guard reading.outcome == .succeeded else {
            switch BrewProblem(in: words) {
            case .neededBy(let names)?:
                self = .needed(by: names.map { ChangePart(needing: $0, in: installed) }, words)
            case let problem?:
                self = .failed(JobReport(problem), words)
            case nil:
                self = .failed(JobReport(words.quote), words)
            }
            return
        }
        // Homebrew doesn't refuse because of these: it can't load them, so it doesn't know.
        if let unseen = installed?.unseenDependents(of: item.id), !unseen.isEmpty {
            self = .needed(
                by: unseen.map { ChangePart(name: $0.id.token, kind: $0.id.kind, item: $0.item, version: $0.version) }, words)
            return
        }
        guard !reading.isCutShort, let dryRun = UninstallDryRun(answer),
              let plan = UninstallPlan(dryRun, for: item, record: record, installed: installed)
        else {
            self = .unclear(words)
            return
        }
        self = .plan(plan, words: words, warnings: BrewOutput(lines: reading.messages.lines.trimmed))
    }
}

extension UninstallPlan {
    /// `nil` if it isn't about uninstalling exactly this item.
    init?(_ dryRun: UninstallDryRun, for item: InstalledItem, record: AppRecord?, installed: InstalledContents?) {
        guard dryRun.requested.count == 1, let requested = dryRun.requested.first,
              ([item.shortName] + item.oldNames).contains(requested.name),
              // Both or neither, so an app is never taken for a tool with the same name.
              (requested.version != nil) == (item.id.kind == .commandLineTool)
        else { return nil }

        let version = requested.version ?? item.version
        self.version = version
        stayingVersions = item.id.kind == .app ? [] : item.versions.filter { $0 != version }
        contents = item.id.kind == .commandLineTool ? .tool : record.map(Contents.app) ?? .unknownApp

        let unused = dryRun.unused.filter {
            // The item itself goes, so what only that needs may go too.
            installed?.unseenDependents(of: .init(kind: .commandLineTool, token: $0)).allSatisfy { $0.id == item.id } != false
        }
        let found = unused.map { ($0, installed?.item(named: $0, kind: .commandLineTool)) }
        extras = found.map { name, extra in
            ChangePart(name: name, kind: .commandLineTool, item: extra?.item, version: extra?.version)
        }
        extrasWithOlderVersions = found.filter { ($0.1?.versions.count ?? 1) > 1 }.map(\.0)
    }
}

extension ChangePart {
    /// Something that needs the item. Homebrew gives only a name, and not what it is.
    fileprivate init(needing name: String, in installed: InstalledContents?) {
        let found = CatalogItem.Kind.allCases.compactMap { installed?.item(named: name, kind: $0) }
        let only = found.count == 1 ? found[0] : nil
        self.init(name: name, kind: only?.id.kind, item: only?.item, version: only?.version)
    }
}
