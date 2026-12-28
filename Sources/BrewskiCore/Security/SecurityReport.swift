import Foundation

/// The last scan, matched against what is installed now. Says only what still holds: what was
/// updated since counts as not checked, whatever the scan found.
public struct SecurityReport: Sendable {
    /// Something that is installed and has known problems.
    public struct Problem: Identifiable, Hashable, Sendable {
        public let installed: InstalledItem
        /// Worst first. Never empty.
        public let vulnerabilities: [Vulnerability]
        /// This was found for the newest version, because Homebrew couldn't tell what is in the one that
        /// is here. Then it is also in the list of what wasn't checked.
        public let isAboutNewest: Bool

        public var id: CatalogItem.ID { installed.id }
        public var worst: Vulnerability.Severity { vulnerabilities[0].severity }
    }

    /// Why nothing can be said about something that is installed.
    public enum Reason: Hashable, Sendable {
        /// Homebrew never checks apps.
        case app
        case skipped
        case unapprovedSource
        case unreadable
        case other
        case aboutNewest
        case changedMeanwhile
        case installedSince
        case updatedSince(from: String)
    }

    /// When the scan ran.
    public let date: Date
    /// Worst first.
    public let problems: [Problem]
    /// By name.
    public let uncheckedTools: [CatalogItem]
    /// All of them, by name.
    public let uncheckedApps: [CatalogItem]
    /// Command-line tools that were checked, and nothing was found for. By name. If Homebrew left some out
    /// without saying which, those are in here too: see `unaccountedCount`.
    public let withoutProblems: [CatalogItem]
    /// How many command-line tools were checked and haven't changed since.
    public let checkedCount: Int
    /// How many Homebrew left out without saying which. They aren't in any of the lists.
    public let unaccountedCount: Int

    private let positions: [CatalogItem.ID: Int]
    private let reasons: [CatalogItem.ID: Reason]

    init(_ scan: SecurityScan, _ installed: InstalledContents) {
        var problems: [Problem] = []
        var tools: [CatalogItem] = []
        var apps: [CatalogItem] = []
        var reasons: [CatalogItem.ID: Reason] = [:]
        var checked = 0
        var fine: [CatalogItem] = []
        for item in installed.items {
            let reason = Self.reason(item, scan)
            if let reason {
                reasons[item.id] = reason
                if item.id.kind == .app { apps.append(item.item) } else { tools.append(item.item) }
            } else {
                checked += 1
            }
            guard reason == nil || reason == .aboutNewest, let found = scan.vulnerabilities[item.id.token], !found.isEmpty
            else {
                if reason == nil { fine.append(item.item) }
                continue
            }
            problems.append(Problem(
                installed: item,
                vulnerabilities: found.sorted { ($1.severity, $0.id) < ($0.severity, $1.id) },
                isAboutNewest: reason == .aboutNewest
            ))
        }
        // What is installed is by name already, and that order stays among equals.
        problems = problems.enumerated().sorted { one, other in
            let (a, b) = (one.element, other.element)
            if a.worst != b.worst { return a.worst > b.worst }
            if a.vulnerabilities.count != b.vulnerabilities.count { return a.vulnerabilities.count > b.vulnerabilities.count }
            return one.offset < other.offset
        }.map(\.element)

        date = scan.date
        self.problems = problems
        withoutProblems = fine
        uncheckedTools = tools
        uncheckedApps = apps
        self.reasons = reasons
        unaccountedCount = scan.unaccountedCount
        checkedCount = max(0, checked - scan.unaccountedCount)
        positions = Dictionary(uniqueKeysWithValues: problems.enumerated().map { ($0.element.id, $0.offset) })
    }

    private static func reason(_ item: InstalledItem, _ scan: SecurityScan) -> Reason? {
        guard item.id.kind == .commandLineTool else { return .app }
        guard let version = scan.tools[item.id.token] else { return .installedSince }
        guard version == SecurityScan.versionKey(of: item) else { return .updatedSince(from: version) }
        return switch scan.gaps[item.id.token] {
        case nil: nil
        case .skipped: .skipped
        case .unapprovedSource: .unapprovedSource
        case .unreadable: .unreadable
        case .other: .other
        case .aboutNewest: .aboutNewest
        case .changedMeanwhile: .changedMeanwhile
        }
    }

    public func problem(of id: CatalogItem.ID) -> Problem? { positions[id].map { problems[$0] } }

    /// `nil` for what was checked, but also for what isn't installed.
    public func reason(of id: CatalogItem.ID) -> Reason? { reasons[id] }
}
