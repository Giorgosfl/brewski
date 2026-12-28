/// What the last security check found, in a few words: for the sidebar and the opening page.
public struct SecuritySummary: Hashable, Sendable {
    /// How many things have a problem.
    public let count: Int
    /// Whether at least one of them is bad enough to hurry.
    public let isSerious: Bool
    public let title: String
    /// Names of the ones it is about.
    public let names: [String]

    /// `nil` when nothing was checked yet or nothing was found. Neither is the same as safe, so there is
    /// nothing to say then.
    public init?(_ report: SecurityReport?) {
        guard let problems = report?.problems, let worst = problems.map(\.worst).max() else { return nil }
        count = problems.count
        isSerious = worst >= .high
        names = problems.map(\.installed.item.displayName)
        let kind = switch worst {
        case .critical: "critical "
        case .high: "serious "
        case .medium, .low, .unknown: ""
        }
        title = count == 1 ? "1 tool with a \(kind)security problem" : "\(count.formatted()) tools with security problems"
    }
}
