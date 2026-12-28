extension CatalogItem {
    /// The version in a form that means something to people. Homebrew writes some as
    /// `3.5.1,4021`, where the second part is only for its own use, and uses `latest` for apps
    /// that always download the newest one.
    public var friendlyVersion: String? {
        guard let version else { return nil }
        return version == "latest" ? "Latest" : Self.friendly(version)
    }

    /// The same for any version of something.
    public static func friendly(_ version: String) -> String {
        version.split(separator: ",").first.map(String.init) ?? version
    }
}
