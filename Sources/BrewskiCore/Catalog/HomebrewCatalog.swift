/// The real catalog from `formulae.brew.sh`, with a copy saved on disk.
///
/// Stub for issue 2: hands out sample data until the download is written.
public struct HomebrewCatalog: CatalogProviding {
    public init() {}

    public func savedCatalog(of kind: CatalogItem.Kind) async -> CatalogSnapshot? {
        nil
    }

    public func latestCatalog(of kind: CatalogItem.Kind) async throws -> CatalogSnapshot {
        try await SampleCatalog().latestCatalog(of: kind)
    }
}
