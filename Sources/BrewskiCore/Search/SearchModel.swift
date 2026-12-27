import Observation

/// What the person is searching for, and what was found.
///
/// Lives here and not in the app so that it can be tested.
@MainActor @Observable
public final class SearchModel {
    /// Everything that should make the search run again.
    public struct Input: Equatable, Sendable {
        public let text: String
        public let filter: CatalogFilter
        public let revision: Int

        public init(text: String, filter: CatalogFilter, revision: Int) {
            self.text = text
            self.filter = filter
            self.revision = revision
        }
    }

    /// What was found, together with the question it answers. By the time it is shown, the
    /// text and filter may already have moved on.
    public struct Outcome: Sendable {
        public let text: String
        public let filter: CatalogFilter
        public let items: [CatalogItem]
        /// How many matches the filter is hiding. Only counted when `items` is empty.
        public let hiddenByFilter: Int
    }

    public var text = ""
    public var filter = CatalogFilter.all
    /// `nil` until the first search of a catalog that has items has finished.
    public private(set) var outcome: Outcome?
    public var results: [CatalogItem]? { outcome?.items }

    typealias Find = @Sendable (CatalogSearch, String, CatalogFilter) async throws -> [CatalogItem]

    @ObservationIgnored private let find: Find
    @ObservationIgnored private var prepared: (items: [CatalogItem], search: Task<CatalogSearch, Never>)?
    @ObservationIgnored private var latestRun = 0

    public convenience init() {
        self.init { try $0.results(matching: $1, filter: $2) }
    }

    /// For tests that need to decide when a search finishes.
    init(find: @escaping Find) {
        self.find = find
    }

    /// Searches with the current text and filter, away from the main thread. Does nothing
    /// more once the task is cancelled or a newer run has started.
    public func run(over items: [CatalogItem]) async {
        latestRun += 1
        let thisRun = latestRun
        guard !items.isEmpty else {
            // Nothing to search yet. An empty result would read as "no matches" as soon as
            // the catalog arrives.
            outcome = nil
            return
        }
        let search = preparedSearch(for: items)
        guard let found = try? await Self.outcome(text: text, filter: filter, search: search, find: find),
            thisRun == latestRun, !Task.isCancelled
        else { return }
        outcome = found
    }

    @concurrent private nonisolated static func outcome(
        text: String,
        filter: CatalogFilter,
        search: Task<CatalogSearch, Never>,
        find: Find
    ) async throws -> Outcome {
        let search = await search.value
        try Task.checkCancellation()
        let items = try await find(search, text, filter)
        let hidden = items.isEmpty && filter != .all ? try await find(search, text, .all).count : 0
        return Outcome(text: text, filter: filter, items: items, hiddenByFilter: hidden)
    }

    /// Prepared once per catalog. It isn't part of the run that asked for it, so typing on
    /// while it is being prepared doesn't start it over.
    private func preparedSearch(for items: [CatalogItem]) -> Task<CatalogSearch, Never> {
        // Quick when nothing changed: arrays that share their storage are equal straight away.
        if let prepared, prepared.items == items { return prepared.search }
        let search = Task.detached(priority: .userInitiated) { CatalogSearch(items) }
        prepared = (items, search)
        return search
    }
}
