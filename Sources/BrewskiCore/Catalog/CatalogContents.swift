import Foundation

/// Everything loaded so far, and what went wrong if it isn't complete.
public struct CatalogContents: Sendable {
    /// Apps and command-line tools together, by name.
    public private(set) var items: [CatalogItem] = []
    /// Goes up every time `items` changes, and only then.
    public private(set) var revision = 0

    private var positions: [CatalogItem.ID: Int] = [:]
    private var snapshots: [CatalogItem.Kind: CatalogSnapshot] = [:]
    private var failedKinds: Set<CatalogItem.Kind> = []

    public init() {}

    public func item(_ id: CatalogItem.ID) -> CatalogItem? {
        positions[id].map { items[$0] }
    }

    /// What couldn't be loaded and has no saved copy to show instead.
    public var missingKinds: [CatalogItem.Kind] {
        CatalogItem.Kind.allCases.filter { failedKinds.contains($0) && snapshots[$0] == nil }
    }

    /// Set when a saved copy is shown because the newest catalog couldn't be loaded:
    /// when that copy was last known to be right.
    public var outOfDateSince: Date? {
        failedKinds.compactMap { snapshots[$0]?.checkedAt }.min()
    }

    func has(_ kind: CatalogItem.Kind) -> Bool {
        snapshots[kind] != nil
    }

    mutating func addSaved(_ saved: [CatalogSnapshot]) {
        show(saved)
    }

    mutating func addLatest(_ latest: CatalogSnapshot) {
        failedKinds.remove(latest.kind)
        show([latest])
    }

    mutating func markFailed(_ kind: CatalogItem.Kind) {
        failedKinds.insert(kind)
    }

    private mutating func show(_ new: [CatalogSnapshot]) {
        let changed = new.contains { snapshots[$0.kind]?.items != $0.items }
        for snapshot in new { snapshots[snapshot.kind] = snapshot }
        guard changed else { return }

        items = snapshots.values.flatMap(\.items).sorted(by: Self.isBefore)
        positions = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0) })
        revision += 1
    }

    /// The order Finder would use, so `iTerm2` isn't after `Zoom`.
    private static func isBefore(_ a: CatalogItem, _ b: CatalogItem) -> Bool {
        switch a.displayName.localizedStandardCompare(b.displayName) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: a.id.description < b.id.description
        }
    }
}
