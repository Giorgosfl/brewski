/// What is happening to an item right now, for any kind of job.
public enum ItemActivity: Hashable, Sendable {
    case waiting
    case working
    case stopping
    /// The job has ended, but what it did isn't in `InstalledStore` yet.
    case finishing

    /// `nil` when nothing is going on.
    @MainActor
    public init?(of id: CatalogItem.ID, in queue: BrewQueue, _ installed: InstalledStore) {
        switch queue.job(for: id)?.state {
        case .waiting: self = .waiting
        case .running: self = .working
        case .stopping: self = .stopping
        case .ended, nil:
            // Only for the items it can be about, or every row would flicker after every job.
            guard installed.isCatchingUp, queue.ended.contains(where: { $0.item == id }) else { return nil }
            self = .finishing
        }
    }

    public var title: String {
        switch self {
        case .waiting: "Waiting"
        case .working, .finishing: "Working…"
        case .stopping: "Stopping…"
        }
    }
}
