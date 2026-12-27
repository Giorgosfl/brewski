extension InstalledItem {
    /// The installed version for a list, in the same form as `CatalogItem.friendlyVersion`.
    /// `version` has it exactly as Homebrew writes it.
    public var friendlyVersion: String? {
        // Homebrew's word for apps whose version it doesn't follow. It says nothing about what is
        // here, so don't call that the latest.
        version == "latest" ? nil : version.map(CatalogItem.friendly)
    }

    /// Whether `other`, from the catalog, is the version that is installed. The catalog leaves out
    /// the revision Homebrew adds, as in `26.15.1_2`, so this can't tell whether there is an update.
    public func looksLike(version other: String?) -> Bool {
        guard let version, let other else { return false }
        if version == other { return true }
        guard version.hasPrefix(other + "_") else { return false }
        return version.dropFirst(other.count + 1).allSatisfy(\.isNumber)
    }
}
