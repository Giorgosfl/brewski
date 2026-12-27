import Foundation

/// The real catalog from `formulae.brew.sh`, with a copy saved on disk.
public struct HomebrewCatalog: CatalogProviding {
    /// Sends a request and returns the answer. Tests put a stand-in here.
    typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    enum Failure: Error, Equatable {
        /// The website answered, but not with a catalog.
        case unexpectedStatus(Int)
        /// The answer couldn't be read, for example a Wi-Fi sign-in page.
        case unreadable
    }

    private let address: URL
    private let copies: SavedCatalogs
    private let homebrewFolder: String
    private let fetch: Fetch

    /// Where Homebrew puts everything on this kind of Mac.
    public static var standardHomebrewFolder: String {
        #if arch(arm64)
            "/opt/homebrew"
        #else
            "/usr/local"
        #endif
    }

    /// `homebrewFolder` is written into notes that mention it.
    public init(homebrewFolder: String = HomebrewCatalog.standardHomebrewFolder) {
        var address = URL(string: "https://formulae.brew.sh/api/")!
        var folder = URL.cachesDirectory.appending(path: "io.github.giorgosfl.brewski/Catalog")
        #if DEBUG
            // For trying the offline and first-launch states without touching the real copy:
            // open -n --env BREWSKI_CATALOG_URL=http://localhost:1/ --env BREWSKI_CATALOG_FOLDER=/some/folder dist/Brewski.app
            let environment = ProcessInfo.processInfo.environment
            if let other = environment["BREWSKI_CATALOG_URL"].flatMap(URL.init(string:)) { address = other }
            if let other = environment["BREWSKI_CATALOG_FOLDER"] { folder = URL(filePath: other) }
        #endif
        self.init(address: address, folder: folder, homebrewFolder: homebrewFolder, fetch: Self.download)
    }

    init(
        address: URL,
        folder: URL,
        homebrewFolder: String = HomebrewCatalog.standardHomebrewFolder,
        fetch: @escaping Fetch
    ) {
        self.address = address
        self.copies = SavedCatalogs(folder: folder)
        self.homebrewFolder = homebrewFolder
        self.fetch = fetch
    }

    @concurrent public func savedCatalog(of kind: CatalogItem.Kind) async -> CatalogSnapshot? {
        (copies.read(kind)?.snapshot).map(fillingInFolder)
    }

    @concurrent public func latestCatalog(of kind: CatalogItem.Kind) async throws -> CatalogSnapshot {
        // Only a copy that can be read counts, so a damaged one is downloaded again in full.
        let saved = copies.read(kind)

        // The saved copy does the caching, so keep the system's own cache out of it.
        var request = URLRequest(
            url: address.appending(path: kind.catalogFile),
            cachePolicy: .reloadIgnoringLocalCacheData
        )
        if let etag = saved?.etag {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        let (data, response) = try await fetch(request)
        let http = response as? HTTPURLResponse
        let now = Date()

        switch (http?.statusCode, saved) {
        case (200, _):
            guard let items = try? CatalogDecoding.items(of: kind, from: data), !items.isEmpty else {
                throw Failure.unreadable
            }
            let snapshot = CatalogSnapshot(kind: kind, items: items, checkedAt: now)
            // Not being able to save only means downloading again next time.
            try? copies.write(snapshot, etag: http?.value(forHTTPHeaderField: "ETag"))
            return fillingInFolder(snapshot)
        case (304, let saved?):
            copies.markChecked(kind, at: now)
            return fillingInFolder(CatalogSnapshot(kind: kind, items: saved.snapshot.items, checkedAt: now))
        case (let status, _):
            throw Failure.unexpectedStatus(status ?? 0)
        }
    }

    /// Done on the way out. The saved copy keeps Homebrew's own text, so it stays right if the
    /// folder changes.
    private func fillingInFolder(_ snapshot: CatalogSnapshot) -> CatalogSnapshot {
        CatalogSnapshot(
            kind: snapshot.kind,
            items: snapshot.items.map { $0.fillingIn(homebrewFolder: homebrewFolder) },
            checkedAt: snapshot.checkedAt
        )
    }

    private static let download: Fetch = { request in
        try await session.data(for: request)
    }

    private static let session = URLSession(configuration: .ephemeral)
}

extension CatalogItem.Kind {
    fileprivate var catalogFile: String {
        switch self {
        case .app: "cask.json"
        case .commandLineTool: "formula.json"
        }
    }
}
