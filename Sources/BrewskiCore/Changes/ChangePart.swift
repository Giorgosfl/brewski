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

    init(name: String, kind: CatalogItem.Kind?, item: CatalogItem?, version: String?, oldVersion: String? = nil) {
        self.name = name
        self.kind = kind
        self.item = item
        self.version = version
        self.oldVersion = oldVersion
    }
}
