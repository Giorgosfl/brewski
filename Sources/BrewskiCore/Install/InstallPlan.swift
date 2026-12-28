import Foundation

/// Everything that installing an item would change, as Homebrew told us beforehand.
public struct InstallPlan: Hashable, Sendable {
    public struct Part: Hashable, Sendable {
        /// As Homebrew wrote it.
        public let name: String
        /// `nil` when Homebrew didn't say and the catalog doesn't tell either.
        public let kind: CatalogItem.Kind?
        /// Its entry in the catalog, if it has one.
        public let item: CatalogItem?
        public let version: String?
        /// The version that is there now, for updates.
        public let oldVersion: String?

        public var displayName: String { item?.displayName ?? name }
    }

    /// Of the item itself. Homebrew only gives it for command-line tools.
    public let version: String?
    /// Of the item itself, without the extras. For example `1.6 MB`.
    public let downloadSize: String?
    /// What comes along because the item needs it.
    public let extras: [Part]
    /// What is already there and gets a newer version.
    public let updates: [Part]
    /// Names of what has to be built on this Mac first, which takes long.
    public let builtFromSource: [String]
}

/// What came of asking Homebrew beforehand.
public enum InstallAnswer: Sendable {
    case plan(InstallPlan, remarks: Remarks)
    /// It would work, but Brewski can't tell what would happen. These are Homebrew's own words.
    case unclear(BrewOutput)
    /// There was nothing Homebrew would install, probably because it is already there.
    case nothingToInstall(BrewOutput)
    case failed(JobReport, BrewOutput)

    /// Things worth knowing that don't change the plan.
    public struct Remarks: Sendable {
        /// Something that will probably get in the way.
        public let problem: BrewProblem?
        /// Homebrew's warnings, if there are any. Empty when `problem` says it already.
        public let warnings: BrewOutput
    }

    /// Whether the item can be installed after this. Never without a dry run that succeeded: see
    /// `BrewCommand.install`.
    public var allowsInstalling: Bool {
        switch self {
        case .plan, .unclear: true
        case .nothingToInstall, .failed: false
        }
    }

    /// - Parameter lookUp: Finds items in the catalog.
    init(_ reading: BrewReading, for item: CatalogItem, lookUp: (CatalogItem.ID) -> CatalogItem?) {
        let answer = String(decoding: reading.data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
        var words = BrewOutput()
        words.lines = Self.trimmed(reading.messages.lines + answer)

        switch reading.outcome {
        case .succeeded:
            break
        case .couldNotStart(let message):
            self = .failed(JobReport("Homebrew couldn't be started: \(message)."), words)
            return
        case .failed, .cancelled:
            let report = BrewProblem(in: words).map { JobReport($0.explanation, advice: $0.advice) }
                ?? JobReport("Homebrew says: “\(words.mainError ?? "nothing at all")”")
            self = .failed(report, words)
            return
        }

        guard !reading.isCutShort, let dryRun = DryRun(answer, about: item.kind) else {
            self = .unclear(words)
            return
        }
        if dryRun.isEmpty {
            self = .nothingToInstall(words)
        } else if let plan = InstallPlan(dryRun, for: item, lookUp: lookUp) {
            let problem = BrewProblem(in: words)
            var warnings = BrewOutput()
            if problem == nil { warnings.lines = Self.trimmed(reading.messages.lines) }
            self = .plan(plan, remarks: Remarks(problem: problem, warnings: warnings))
        } else {
            self = .unclear(words)
        }
    }

    /// Without empty lines at the start and the end.
    private static func trimmed(_ lines: [String]) -> [String] {
        let isEmpty = { (line: String) in line.allSatisfy(\.isWhitespace) }
        return Array(lines.drop(while: isEmpty).reversed().drop(while: isEmpty).reversed())
    }
}

extension InstallPlan {
    /// `nil` if it isn't about installing exactly this item.
    init?(_ dryRun: DryRun, for item: CatalogItem, lookUp: (CatalogItem.ID) -> CatalogItem?) {
        let requested = dryRun.parts(.install, .requested)
        guard requested.count == 1, requested[0].name == item.token, dryRun.parts(.upgrade, .requested).isEmpty
        else { return nil }

        func part(_ part: DryRun.Part) -> Part {
            let kind = Self.kind(of: part.name, neededBy: item, lookUp: lookUp)
            return Part(
                name: part.name,
                kind: kind,
                item: kind.flatMap { lookUp(.init(kind: $0, token: part.name)) },
                version: part.version,
                oldVersion: part.oldVersion
            )
        }
        version = requested[0].version
        downloadSize = requested[0].size.map { $0.replacing(/([0-9])([A-Za-z])/) { "\($0.1) \($0.2)" } }
        extras = dryRun.parts(.install, .dependencies).map(part)
        updates = (dryRun.parts(.upgrade, .dependencies) + dryRun.parts(.upgrade, .dependents)
            + dryRun.parts(.install, .dependents)).map(part)
        builtFromSource = dryRun.builtFromSource
    }

    /// Tools only need tools. For what an app needs, Homebrew gives names and not what they are.
    private static func kind(
        of name: String, neededBy item: CatalogItem, lookUp: (CatalogItem.ID) -> CatalogItem?
    ) -> CatalogItem.Kind? {
        if item.kind == .commandLineTool { return .commandLineTool }
        if let known = item.dependencies.first(where: { $0.token == name }) { return known.kind }
        let kinds = CatalogItem.Kind.allCases.filter { lookUp(.init(kind: $0, token: name)) != nil }
        return kinds.count == 1 ? kinds[0] : nil
    }
}
