/// Finds and ranks catalog items.
///
/// Stub for issue 3: applies the filter but ignores the text.
public enum CatalogSearch {
    /// The items to show, best match first. With no text, keeps the order it was given.
    public static func results(
        in items: [CatalogItem],
        matching text: String,
        filter: CatalogFilter
    ) -> [CatalogItem] {
        items.filter { filter.includes($0.kind) }
    }
}
