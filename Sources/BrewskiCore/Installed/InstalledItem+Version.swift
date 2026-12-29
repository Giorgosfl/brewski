extension InstalledItem {
    /// The installed version for a list, in the same form as `CatalogItem.friendlyVersion`.
    /// `version` has it exactly as Homebrew writes it.
    public var friendlyVersion: String? {
        // Homebrew's word for apps whose version it doesn't follow. It says nothing about what is
        // here, so don't call that the latest.
        version == "latest" ? nil : version.map(CatalogItem.friendly)
    }
}
