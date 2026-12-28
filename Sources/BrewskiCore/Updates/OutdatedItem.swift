/// Something that is installed and for which Homebrew has a newer version.
public struct OutdatedItem: Identifiable, Hashable, Sendable {
    /// As in `InstalledItem`, so with the source in the name if that is an unofficial one.
    public let item: CatalogItem
    /// The version that is here, exactly as Homebrew writes it.
    public let oldVersion: String?
    /// The version it would get, just as exactly: `26.15.1_3` is newer than `26.15.1_2`.
    public let newVersion: String
    /// Held at its version, so it stays as it is.
    public let isHeld: Bool
    /// See `InstalledItem.updatesItself`.
    public let updatesItself: Bool

    public var id: CatalogItem.ID { item.id }

    /// For a list, such as `5.5.0 → 5.6.0`.
    public var versionText: String { VersionChange(from: oldVersion, to: newVersion).text }

    /// The same apart. `old` is `nil` if that isn't known.
    public var versions: (old: String?, new: String) {
        let change = VersionChange(from: oldVersion, to: newVersion)
        return (change.old, change.new)
    }
}

/// One entry in the answer of `brew outdated`.
struct OutdatedEntry: Hashable, Sendable {
    let kind: CatalogItem.Kind
    /// Homebrew leaves the source out for apps, but not for tools.
    let name: String
    let installedVersions: [String]
    let newVersion: String
    let isHeld: Bool
}
