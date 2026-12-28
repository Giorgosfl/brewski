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

    /// Makes sure that an item is in the results, for opening it from somewhere else. Empties the
    /// search box or widens the filter only if they are what hides it.
    public func reveal(_ id: CatalogItem.ID) {
        if isUpToDate, let results, results.contains(where: { $0.id == id }) { return }
        text = ""
        if !filter.includes(id.kind) { filter = .all }
    }

    /// Whether the search has left this item out. `false` as long as the results are still about an
    /// earlier text or filter: then there is no telling.
    public func isHiding(_ id: CatalogItem.ID) -> Bool {
        guard isUpToDate, let results else { return false }
        return !results.contains { $0.id == id }
    }

    private var isUpToDate: Bool { outcome?.text == text && outcome?.filter == filter }

    typealias Find = @Sendable (CatalogSearch, String, CatalogFilter) async throws -> [CatalogItem]

    typealias Pause = @Sendable () async throws -> Void

    @ObservationIgnored private let find: Find
    /// Waits for a short break in typing. Ends early, by throwing, when cancelled.
    @ObservationIgnored private let pause: Pause
    /// The text of the newest run, to tell typing from a new filter or catalog.
    @ObservationIgnored private var latestText = ""
    @ObservationIgnored private var prepared: (items: [CatalogItem], search: Task<CatalogSearch, Never>)?
    @ObservationIgnored private var latestRun = 0

    public convenience init() {
        self.init(
            pause: { try await Task.sleep(for: .milliseconds(200)) },
            find: { try $0.results(matching: $1, filter: $2) }
        )
    }

    /// For tests that need to decide when a pause or a search finishes.
    init(pause: @escaping Pause = {}, find: @escaping Find) {
        self.pause = pause
        self.find = find
    }

    /// Searches with the current text and filter, away from the main thread. Does nothing
    /// more once the task is cancelled or a newer run has started.
    ///
    /// While someone is typing it first waits for a short pause. A new filter, a new catalog
    /// and emptying the search box take effect straight away.
    public func run(over items: [CatalogItem]) async {
        latestRun += 1
        let thisRun = latestRun
        let isTyping = text != latestText && !text.allSatisfy(\.isWhitespace)
        latestText = text
        guard !items.isEmpty else {
            // Nothing to search yet. An empty result would read as "no matches" as soon as
            // the catalog arrives.
            outcome = nil
            return
        }
        let search = preparedSearch(for: items)
        if isTyping {
            guard (try? await pause()) != nil, thisRun == latestRun, !Task.isCancelled else { return }
        }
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
