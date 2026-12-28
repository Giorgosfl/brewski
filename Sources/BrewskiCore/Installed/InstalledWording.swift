extension InstalledContents {
    /// Why an extra is here, for in its row: `Needed by node, curl and 2 more`.
    public func neededByText(_ id: CatalogItem.ID) -> String {
        let names = dependents(of: id).map(\.displayName)
        guard !names.isEmpty else { return "Nothing that is installed needs it" }
        guard names.count > 3 else { return "Needed by \(names.asList)" }
        return "Needed by \(names[0]), \(names[1]) and \((names.count - 2).formatted()) more"
    }

    /// About the apps that get new versions without Homebrew. `nil` if there are none.
    /// - Parameter areIncluded: Whether all of them are in the list of updates.
    public func selfUpdatingText(areIncluded: Bool) -> String? {
        let names = items.filter { $0.updatesItself && $0.id.kind == .app }.map(\.item.displayName)
        guard !names.isEmpty else { return nil }
        let isOne = names.count == 1
        return areIncluded
            ? "\(names.asList) \(isOne ? "is" : "are") in the list when there is something newer. "
                + "\(isOne ? "It" : "They") would also update by \(isOne ? "itself" : "themselves")."
            : "\(names.asList) \(isOne ? "keeps itself" : "keep themselves") up to date. "
                + "Brewski only lists \(isOne ? "it" : "them") when Homebrew can see that \(isOne ? "it is" : "they are") behind."
    }

    /// The things that wouldn't work any more without this one, in a sentence. `nil` if there are none.
    public func breaksText(_ id: CatalogItem.ID) -> String? {
        let names = dependents(of: id).map(\.displayName)
        return names.isEmpty ? nil : "Uninstalling it would break \(names.asList)."
    }
}

extension SecurityReport.Problem {
    /// How bad the worst is, for in a sentence: `critical security problem`.
    public var levelInSentence: String {
        let level = switch worst {
        case .critical: "critical"
        case .high: "serious"
        case .medium, .low, .unknown: "known"
        }
        return "\(level) security \(vulnerabilities.count == 1 ? "problem" : "problems")"
    }
}
