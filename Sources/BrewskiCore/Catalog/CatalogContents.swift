import Foundation

/// Everything loaded so far, and what went wrong if it isn't complete.
public struct CatalogContents: Sendable {
    /// Apps and command-line tools together, by name.
    public private(set) var items: [CatalogItem] = []
    /// Goes up every time `items` changes, and only then.
    public private(set) var revision = 0
    /// Items with the same name as another of their kind, such as the normal and the preview
    /// version of an app. Only `token` always tells these apart, so show it with them.
    public private(set) var lookAlikes: Set<CatalogItem.ID> = []

    private var positions: [CatalogItem.ID: Int] = [:]
    private var snapshots: [CatalogItem.Kind: CatalogSnapshot] = [:]
    private var failures: [CatalogItem.Kind: Trouble] = [:]

    public init() {}

    public func item(_ id: CatalogItem.ID) -> CatalogItem? {
        positions[id].map { items[$0] }
    }

    /// What couldn't be loaded and has no saved copy to show instead.
    public var missingKinds: [CatalogItem.Kind] {
        CatalogItem.Kind.allCases.filter { failures[$0] != nil && snapshots[$0] == nil }
    }

    /// Set when a saved copy is shown because the newest catalog couldn't be loaded:
    /// when that copy was last known to be right.
    public var outOfDateSince: Date? {
        failures.keys.compactMap { snapshots[$0]?.checkedAt }.min()
    }

    /// Why the newest catalog couldn't be loaded, if so. Both kinds come from the same website, so one
    /// reason is enough.
    public var trouble: Trouble? {
        CatalogItem.Kind.allCases.compactMap { failures[$0] }.first
    }

    func has(_ kind: CatalogItem.Kind) -> Bool {
        snapshots[kind] != nil
    }

    mutating func addSaved(_ saved: [CatalogSnapshot]) {
        show(saved)
    }

    mutating func addLatest(_ latest: CatalogSnapshot) {
        failures[latest.kind] = nil
        show([latest])
    }

    mutating func markFailed(_ kind: CatalogItem.Kind, _ trouble: Trouble) {
        failures[kind] = trouble
    }

    private mutating func show(_ new: [CatalogSnapshot]) {
        let changed = new.contains { snapshots[$0.kind]?.items != $0.items }
        for snapshot in new { snapshots[snapshot.kind] = snapshot }
        guard changed else { return }

        items = snapshots.values.flatMap(\.items).sorted(by: CatalogItem.isBefore)
        positions = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0) })
        lookAlikes = CatalogItem.lookAlikes(in: items)
        revision += 1
    }
}

extension CatalogItem {
    /// An app and a tool with the same name don't count, because their kind is always shown.
    static func lookAlikes(in items: [CatalogItem]) -> Set<CatalogItem.ID> {
        var firstWithName: [CatalogItem.ID: CatalogItem.ID] = [:]
        var found: Set<CatalogItem.ID> = []
        for item in items {
            let name = CatalogItem.ID(kind: item.kind, token: item.displayName.lowercased())
            if let first = firstWithName[name] {
                found.formUnion([first, item.id])
            } else {
                firstWithName[name] = item.id
            }
        }
        return found
    }

    /// The order Finder would use, so `iTerm2` isn't after `Zoom`.
    static func isBefore(_ a: CatalogItem, _ b: CatalogItem) -> Bool {
        switch a.displayName.localizedStandardCompare(b.displayName) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: a.id.description < b.id.description
        }
    }
}
