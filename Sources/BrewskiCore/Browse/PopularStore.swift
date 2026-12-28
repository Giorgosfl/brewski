import Observation

/// What is popular, for the opening page of Browse.
@MainActor @Observable
public final class PopularStore {
    public enum State: Sendable {
        case loading
        case loaded(PopularCounts)
        case failed
    }

    public private(set) var state = State.loading
    public private(set) var isLoading = false

    public var counts: PopularCounts? {
        if case .loaded(let counts) = state { counts } else { nil }
    }

    @ObservationIgnored private let load: @Sendable () async throws -> PopularCounts

    public convenience init() {
        let items = PopularItems()
        self.init { try await items.counts() }
    }

    init(load: @escaping @Sendable () async throws -> PopularCounts) {
        self.load = load
    }

    /// Can be called as often as anyone likes: the copy on this Mac answers most of the time. What is
    /// there stays until there is something newer.
    public func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if let counts = try? await load() {
            if counts != self.counts { state = .loaded(counts) }
        } else if counts == nil {
            state = .failed
        }
    }
}
