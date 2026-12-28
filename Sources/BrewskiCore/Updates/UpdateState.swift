/// What to show where an item can be updated.
public enum UpdateState: Hashable, Sendable {
    /// The only state with a button that works.
    case available
    case busy(ItemActivity)
    /// There is a newer version, but it stays at the one it has.
    case held
    /// There is nothing newer that Brewski knows of, or it isn't installed.
    case nothingNewer
    case noHomebrew
    /// What is installed may have changed since it was last read.
    case unknown
}

/// What became of one update, for as long as its row stays in the list.
public struct UpdateResult: Identifiable, Sendable {
    public let item: CatalogItem
    public let oldVersion: String?
    /// Looked up afterwards. `nil` if it is gone, or that isn't known.
    public let versionNow: String?
    public let isUpdated: Bool
    public let report: JobReport
    /// Everything Homebrew said, for when it didn't work.
    public let words: BrewOutput

    public var trouble: Trouble { Trouble(report, words) }

    public var id: CatalogItem.ID { item.id }

    /// For a list, such as `5.5.0 → 5.6.0`.
    public var versionText: String? {
        guard isUpdated, let versionNow else { return oldVersion.map(CatalogItem.friendly) }
        return VersionChange(from: oldVersion, to: versionNow).text
    }
}

/// How far a series of updates is.
public struct UpdateProgress: Hashable, Sendable {
    public let total: Int
    public let updated: Int
    public let failed: Int
    /// Stopped before their turn. Nothing happened to these.
    public let notStarted: Int
    public let isStopping: Bool

    public var ended: Int { updated + failed + notStarted }
    public var isOver: Bool { ended == total }

    /// In words, for above the list.
    public var text: String {
        guard isOver else {
            return isStopping ? "Stopping…" : total == 1 ? "Updating…" : "Updating \(min(ended + 1, total)) of \(total)…"
        }
        return [
            updated > 0 ? "\(updated) updated" : nil,
            failed > 0 ? "\(failed) didn't work" : nil,
            notStarted > 0 ? "\(notStarted) not started" : nil,
        ].compactMap(\.self).joined(separator: ", ")
    }
}
