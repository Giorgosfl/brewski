/// What is installed and being dropped by Homebrew, or already has been.
public struct PhasingOutReport: Sendable {
    public struct Entry: Identifiable, Hashable, Sendable {
        public let installed: InstalledItem
        public let stage: PhasingOutStage
        /// It came from Homebrew's official list, and certainly isn't in there any more.
        public let isGone: Bool
        /// Installed things that don't work without it, the ones someone chose first.
        public let neededBy: [CatalogItem]

        public var id: CatalogItem.ID { installed.id }
    }

    /// By name, as all of these.
    public let unavailable: [CatalogItem]
    public let phasingOut: [CatalogItem]
    /// Homebrew has no current information about these, so nobody can say.
    public let unclear: [CatalogItem]
    /// Those of `unclear` whose source has to be approved first.
    let unapprovedIDs: Set<CatalogItem.ID>

    /// Whether each of them is gone from the official list.
    private let found: [CatalogItem.ID: (item: InstalledItem, isGone: Bool)]
    /// Only there when something was found.
    private let dependents: Dependents?

    public var isEmpty: Bool { found.isEmpty }

    /// `nil` when nothing is known to be wrong with it.
    public func entry(_ id: CatalogItem.ID) -> Entry? {
        found[id].map { item, isGone in
            // What needs it is only looked up when someone asks, so not for the whole list.
            Entry(
                installed: item, stage: Self.stage(item, isGone: isGone), isGone: isGone,
                neededBy: dependents?.of(id) ?? [])
        }
    }

    private static func stage(_ item: InstalledItem, isGone: Bool) -> PhasingOutStage {
        isGone || item.item.isDisabled ? .unavailable : .phasingOut
    }

    /// - Parameter catalog: Homebrew's official list, to be certain that something isn't in there.
    init(_ installed: InstalledContents, catalog: CatalogContents) {
        var found: [CatalogItem.ID: (item: InstalledItem, isGone: Bool)] = [:]
        var unavailable: [CatalogItem] = []
        var phasingOut: [CatalogItem] = []
        var unclear: [CatalogItem] = []

        for item in installed.items {
            // Homebrew couldn't find it in its own list, and it isn't in the one from the website either.
            // One of them alone can be out of date, or damaged.
            let isGone = item.knowledge == .ownCopy(isOfficial: true)
                && catalog.has(item.id.kind) && catalog.item(item.id) == nil
            guard isGone || item.item.isDisabled || item.item.isDeprecated else {
                if item.knowledge != .list || item.source?.needsApproval == true { unclear.append(item.item) }
                continue
            }
            found[item.id] = (item, isGone)
            switch Self.stage(item, isGone: isGone) {
            case .unavailable: unavailable.append(item.item)
            case .phasingOut: phasingOut.append(item.item)
            }
        }
        self.found = found
        dependents = found.isEmpty ? nil : Dependents(installed)
        self.unavailable = unavailable
        self.phasingOut = phasingOut
        self.unclear = unclear
        unapprovedIDs = Set(installed.unapproved.map(\.id))
    }
}

/// Which installed things need which, looked up from the other side.
private struct Dependents {
    private let installed: InstalledContents
    private var direct: [CatalogItem.ID: [CatalogItem.ID]] = [:]

    init(_ installed: InstalledContents) {
        self.installed = installed
        for item in installed.items {
            for need in item.needs {
                // Homebrew can use an old name here, or leave out the source.
                guard let id = installed.item(named: need.token, kind: need.kind)?.id, id != item.id else { continue }
                direct[id, default: []].append(item.id)
            }
        }
    }

    /// Also through others: an app may need a tool only because something it uses does.
    func of(_ id: CatalogItem.ID) -> [CatalogItem] {
        var found: Set<CatalogItem.ID> = [id]
        var next = [id]
        while let current = next.popLast() {
            for dependent in direct[current] ?? [] where found.insert(dependent).inserted { next.append(dependent) }
        }
        found.remove(id)
        guard !found.isEmpty else { return [] }
        let items = found.compactMap(installed.item).sorted { CatalogItem.isBefore($0.item, $1.item) }
        return (items.filter { !$0.isExtra } + items.filter(\.isExtra)).map(\.item)
    }
}
