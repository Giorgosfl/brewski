/// Two versions to show side by side.
struct VersionChange {
    let old: String?
    let new: String

    init(from old: String?, to new: String) {
        // Shortened as everywhere else, unless the difference would then be gone.
        let short = (old.map(CatalogItem.friendly), CatalogItem.friendly(new))
        (self.old, self.new) = short.0 == short.1 ? (old, new) : short
    }

    var text: String { old.map { "\($0) → \(new)" } ?? new }
}
