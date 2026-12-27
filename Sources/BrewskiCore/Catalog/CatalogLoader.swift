/// Loads both catalogs: first the saved copies, then the newest ones.
public struct CatalogLoader: Sendable {
    private let provider: any CatalogProviding

    public init(provider: any CatalogProviding) {
        self.provider = provider
    }

    /// Continues from `start` and hands out the contents after each step. All the work happens
    /// away from the caller's thread. Apps and tools don't wait for each other, and one failing
    /// doesn't affect the other.
    public func load(from start: CatalogContents) -> AsyncStream<CatalogContents> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .userInitiated) { [provider] in
                var contents = start

                let unread = CatalogItem.Kind.allCases.filter { !contents.has($0) }
                let saved = await withTaskGroup(of: CatalogSnapshot?.self) { group in
                    for kind in unread { group.addTask { await provider.savedCatalog(of: kind) } }
                    return await group.reduce(into: []) { $0.append($1) }.compactMap(\.self)
                }
                if !saved.isEmpty {
                    contents.addSaved(saved)
                    continuation.yield(contents)
                }

                await withTaskGroup(of: (CatalogItem.Kind, CatalogSnapshot?).self) { group in
                    for kind in CatalogItem.Kind.allCases {
                        group.addTask { (kind, try? await provider.latestCatalog(of: kind)) }
                    }
                    for await (kind, latest) in group {
                        if let latest { contents.addLatest(latest) } else { contents.markFailed(kind) }
                        continuation.yield(contents)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
