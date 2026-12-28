import Foundation

/// The result of the last scan that worked, together with what was installed at that moment. That is
/// what makes it possible to tell later on what it still applies to.
struct SecurityScan: Hashable, Codable, Sendable {
    enum Gap: Hashable, Codable, Sendable {
        case skipped
        case unapprovedSource
        case unreadable
        /// A reason that Brewski doesn't know.
        case other
        case aboutNewest
        /// It may have changed while the scan was going on.
        case changedMeanwhile
    }

    let date: Date
    /// The command-line tools that were there, with their version. See `versionKey(of:)`.
    let tools: [String: String]
    /// By name, as in `tools`. Without what Homebrew has solved with a patch of its own.
    let vulnerabilities: [String: [Vulnerability]]
    /// What wasn't looked up, or not properly.
    let gaps: [String: Gap]
    /// How many tools Homebrew left out without a word. It doesn't say which.
    let unaccountedCount: Int

    /// - Parameters:
    ///   - before: What was installed when the scan began.
    ///   - after: What was installed when it was over.
    ///   - touched: What something was done to in the meantime.
    init(
        _ answer: SecurityAnswer, date: Date, before: InstalledContents, after: InstalledContents, touched: Set<CatalogItem.ID>
    ) {
        self.date = date
        var tools: [String: String] = [:]
        var gaps: [String: Gap] = [:]
        for item in before.items where item.id.kind == .commandLineTool {
            guard let now = after.item(item.id) else { continue }
            tools[item.id.token] = Self.versionKey(of: now)
            if Self.versionKey(of: now) != Self.versionKey(of: item) || touched.contains(item.id) {
                gaps[item.id.token] = .changedMeanwhile
            }
        }
        let settledCount = tools.count - gaps.count

        // The scan can use a short name where Brewski has the source in front, or the other way around.
        func token(_ name: String) -> String {
            (after.item(named: name, kind: .commandLineTool) ?? before.item(named: name, kind: .commandLineTool))?.id.token ?? name
        }
        func note(_ gap: Gap, _ name: String) {
            let token = token(name)
            if gaps[token] == nil { gaps[token] = gap }
        }
        answer.aboutNewest.forEach { note(.aboutNewest, $0) }
        answer.skipped.forEach { note(.skipped, $0) }
        for (name, reason) in answer.unscanned {
            note(reason == "untrusted_tap" ? .unapprovedSource : reason == "resolution_error" ? .unreadable : .other, name)
        }

        var vulnerabilities: [String: [Vulnerability]] = [:]
        for finding in answer.findings where !finding.vulnerabilities.isEmpty {
            vulnerabilities[token(finding.name), default: []] += finding.vulnerabilities
        }
        self.tools = tools
        self.gaps = gaps
        self.vulnerabilities = vulnerabilities
        unaccountedCount = max(0, settledCount - answer.checkedCount - answer.skipped.count - answer.unscanned.count)
    }

    /// The version in use. When Homebrew can't tell which one that is, all that are there.
    static func versionKey(of item: InstalledItem) -> String {
        item.version ?? item.versions.sorted().joined(separator: " ")
    }
}

/// The last result on disk, next to the copies of the catalog.
struct SavedSecurityScan: Sendable {
    /// Raise this when `SecurityScan` changes, or what is read from Homebrew's answer.
    static let format = 1

    private struct Contents: Codable {
        let format: Int
        let scan: SecurityScan
    }

    let file: URL

    /// `nil` if there is none, or it is damaged or from another version of Brewski.
    func read() -> SecurityScan? {
        guard let data = try? Data(contentsOf: file),
              let contents = try? JSONDecoder().decode(Contents.self, from: data),
              contents.format == Self.format
        else { return nil }
        return contents.scan
    }

    func write(_ scan: SecurityScan) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(Contents(format: Self.format, scan: scan)).write(to: file, options: .atomic)
    }
}
