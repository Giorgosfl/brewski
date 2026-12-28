/// Everything installed at one moment.
public struct InstalledContents: Hashable, Sendable {
    /// Apps and command-line tools together, by name.
    public let items: [InstalledItem]
    /// What the person chose to install, by name.
    public let chosen: [CatalogItem]
    /// What came along because something else needs it, by name.
    public let extras: [CatalogItem]
    /// Items with the same name as another of their kind. See `CatalogContents.lookAlikes`.
    public let lookAlikes: Set<CatalogItem.ID>

    private let positions: [CatalogItem.ID: Int]
    private let positionsByName: [CatalogItem.ID: Int]
    /// What needs something, looked up from the other side.
    private let direct: [CatalogItem.ID: [CatalogItem.ID]]

    public init(_ unsorted: [InstalledItem]) {
        var positions: [CatalogItem.ID: Int] = [:]
        var byName: [CatalogItem.ID: Int] = [:]
        var items: [InstalledItem] = []
        for item in unsorted.sorted(by: { CatalogItem.isBefore($0.item, $1.item) }) where positions[item.id] == nil {
            positions[item.id] = items.count
            items.append(item)
        }
        // Current names win from old ones.
        for names in [{ [$0.item.token] }, { [$0.shortName] }, { $0.oldNames }] as [(InstalledItem) -> [String]] {
            for (position, item) in items.enumerated() {
                for name in names(item) {
                    let id = CatalogItem.ID(kind: item.id.kind, token: name)
                    if byName[id] == nil { byName[id] = position }
                }
            }
        }
        self.items = items
        self.positions = positions
        positionsByName = byName
        chosen = items.filter { !$0.isExtra }.map(\.item)
        extras = items.filter(\.isExtra).map(\.item)
        lookAlikes = CatalogItem.lookAlikes(in: items.map(\.item))

        var direct: [CatalogItem.ID: [CatalogItem.ID]] = [:]
        for item in items {
            for need in item.needs {
                // Homebrew can use an old name here, or leave out the source.
                guard let position = byName[need], items[position].id != item.id else { continue }
                direct[items[position].id, default: []].append(item.id)
            }
        }
        self.direct = direct
    }

    /// Installed things that don't work without this one, the ones someone chose first. Also through
    /// others: an app may need a tool only because something it uses does.
    public func dependents(of id: CatalogItem.ID) -> [CatalogItem] {
        var found: Set<CatalogItem.ID> = [id]
        var next = [id]
        while let current = next.popLast() {
            for dependent in direct[current] ?? [] where found.insert(dependent).inserted { next.append(dependent) }
        }
        found.remove(id)
        guard !found.isEmpty else { return [] }
        let items = found.compactMap { positions[$0] }.sorted().map { self.items[$0] }
        return (items.filter { !$0.isExtra } + items.filter(\.isExtra)).map(\.item)
    }

    /// Things that Homebrew leaves alone until their source is approved, by name.
    public var unapproved: [InstalledItem] { items.filter { $0.source?.needsApproval == true } }

    /// Installed things that need this tool although Homebrew can't see that, because it can't load them.
    /// It would call the tool unneeded, and doesn't refuse to uninstall it.
    func unseenDependents(of id: CatalogItem.ID) -> [InstalledItem] {
        guard let tool = item(id) ?? item(named: id.token, kind: id.kind) else { return [] }
        return items.filter { other in
            other.knowledge == .nothing && other.needs.contains { need in
                item(named: need.token, kind: need.kind)?.id == tool.id
            }
        }
    }

    public var isEmpty: Bool { items.isEmpty }

    public func item(_ id: CatalogItem.ID) -> InstalledItem? {
        positions[id].map { items[$0] }
    }

    /// For names in the output of a command. Homebrew leaves the source out of some of them, and
    /// something that was renamed can still have its old name. Use `item(_:)` for catalog items.
    public func item(named name: String, kind: CatalogItem.Kind) -> InstalledItem? {
        positionsByName[.init(kind: kind, token: name)].map { items[$0] }
    }
}
