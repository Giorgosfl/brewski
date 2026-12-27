import Foundation

/// Somewhere the catalog can come from: Homebrew's website, or sample data.
///
/// Apps and command-line tools are separate downloads, so each is asked for on its own.
public protocol CatalogProviding: Sendable {
    /// The copy saved on this Mac, or `nil` if there is none. Never uses the network.
    func savedCatalog(of kind: CatalogItem.Kind) async -> CatalogSnapshot?

    /// The newest catalog. Throws if it can't be fetched, for example with no internet.
    func latestCatalog(of kind: CatalogItem.Kind) async throws -> CatalogSnapshot
}

/// The catalog for one kind of item at one moment.
public struct CatalogSnapshot: Hashable, Sendable {
    public let kind: CatalogItem.Kind
    public let items: [CatalogItem]
    /// When this copy was last known to match Homebrew's website.
    public let checkedAt: Date

    public init(kind: CatalogItem.Kind, items: [CatalogItem], checkedAt: Date) {
        self.kind = kind
        self.items = items
        self.checkedAt = checkedAt
    }
}
