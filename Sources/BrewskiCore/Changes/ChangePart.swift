/// Something that a change to one item also affects, such as an extra that comes along or goes.
public struct ChangePart: Hashable, Sendable {
    /// As Homebrew wrote it.
    public let name: String
    /// `nil` when Homebrew didn't say and the catalog doesn't tell either.
    public let kind: CatalogItem.Kind?
    /// What is known about it, if anything.
    public let item: CatalogItem?
    public let version: String?
    /// The version that is there now, for updates.
    public let oldVersion: String?

    public var displayName: String { item?.displayName ?? name }

    /// The version, or both of them for an update, such as `5.5.0 → 5.6.0`.
    public var versionText: String? {
        version.map { version in oldVersion.map { VersionChange(from: $0, to: version).text } ?? version }
    }

    /// The same apart. `old` is only there for updates.
    public var versions: (old: String?, new: String)? {
        version.map { version in
            let change = VersionChange(from: oldVersion, to: version)
            return (change.old, change.new)
        }
    }

    init(name: String, kind: CatalogItem.Kind?, item: CatalogItem?, version: String?, oldVersion: String? = nil) {
        self.name = name
        self.kind = kind
        self.item = item
        self.version = version
        self.oldVersion = oldVersion
    }
}

extension InstalledContents {
    /// Whether it is there now, whatever it is if that isn't known.
    func has(_ part: ChangePart) -> Bool {
        let kinds = part.kind.map { [$0] } ?? CatalogItem.Kind.allCases
        return kinds.contains { item(named: part.name, kind: $0) != nil }
    }
}
