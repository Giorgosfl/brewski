import Foundation

/// The unofficial source that something installed comes from, and whether it is approved.
///
/// Homebrew loads nothing from a source that isn't approved. It then leaves the item out of most of its
/// answers without a word: no updates, and no check for security problems.
public struct ItemSource: Hashable, Sendable {
    public let item: UnofficialItem
    public let approval: Approval

    public enum Approval: Hashable, Sendable {
        /// Only this item.
        case item
        /// Everything from the source. Not done by Brewski.
        case wholeSource
        case missing
        /// The source itself isn't on this Mac any more, so approving it would change nothing.
        case sourceIsGone
        /// Homebrew didn't give a usable answer.
        case unknown
    }

    /// Homebrew leaves the item alone until someone approves it.
    public var needsApproval: Bool { approval == .missing }
}

/// What `brew trust --json=v1` says.
struct Approvals: Sendable {
    private let tools: [String]
    private let apps: [String]

    init?(_ data: Data) {
        guard let answer = try? JSONDecoder().decode(JSONValue.self, from: data),
              let tools = answer["formulae"]?.list, let apps = answer["casks"]?.list
        else { return nil }
        self.tools = tools.compactMap(\.text)
        self.apps = apps.compactMap(\.text)
    }

    func approval(of item: UnofficialItem, from source: SourceDetails) -> ItemSource.Approval {
        guard source.isHere else { return .sourceIsGone }
        if source.isApprovedAsWhole { return .wholeSource }
        let isApproved = (item.kind == .app ? apps : tools).contains { entry in
            let entry = entry.lowercased()
            if entry == item.fullName.lowercased() { return true }
            // For a source at another address Homebrew writes down that address and not the name.
            let ending = "/\(item.name.lowercased())"
            guard let address = source.address, entry.hasSuffix(ending) else { return false }
            return SourceDetails.plain(String(entry.dropLast(ending.count))) == SourceDetails.plain(address)
        }
        return isApproved ? .item : .missing
    }

    /// Whether these are approved now. Only reads.
    static func read(for items: [UnofficialItem], using runner: BrewRunner) async -> [UnofficialItem: ItemSource.Approval] {
        guard !items.isEmpty else { return [:] }
        var names: [SourceName] = []
        for item in items where !names.contains(item.source) { names.append(item.source) }
        async let details = SourceDetails.read(names, using: runner)
        async let reading = runner.read(.approvals)
        let answer = await reading
        guard let details = await details, answer.outcome == .succeeded, let approvals = Approvals(answer.data) else {
            return Dictionary(items.map { ($0, .unknown) }, uniquingKeysWith: { first, _ in first })
        }
        return Dictionary(items.map { item in
            (item, details.first { $0.name == item.source }.map { approvals.approval(of: item, from: $0) } ?? .unknown)
        }, uniquingKeysWith: { first, _ in first })
    }
}
