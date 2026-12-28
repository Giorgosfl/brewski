extension PhasingOutStage {
    public var title: String {
        switch self {
        case .unavailable: "Unavailable"
        case .phasingOut: "Phasing out"
        }
    }

    /// What it means, for a whole group.
    public var explanation: String {
        switch self {
        case .unavailable:
            "Homebrew doesn't install or update these any more. What is on this Mac keeps working for now, "
                + "but gets no more fixes from Homebrew. Look for something to replace it when you can."
        case .phasingOut:
            "These still work, and Homebrew still offers them, but it is going to stop doing that. "
                + "Nothing has to be done today. There is time to look for something else."
        }
    }
}

extension PhasingOutReport {
    /// How many there are, in one line.
    public var headline: String {
        let count = unavailable.count + phasingOut.count
        guard count > 0 else {
            return unclear.isEmpty ? "Nothing installed is being phased out" : "Nothing found that is being phased out"
        }
        let subject = count == 1 ? "1 thing you have installed is" : "\(count.formatted()) things you have installed are"
        if phasingOut.isEmpty { return "\(subject) no longer available from Homebrew" }
        if unavailable.isEmpty { return "\(subject) being phased out" }
        return "\(subject) unavailable or being phased out"
    }

    /// `nil` when everything could be looked up.
    public var unclearText: String? {
        func names(_ items: [CatalogItem]) -> String { items.map(\.displayName).asList }
        let unapproved = unclear.filter { unapprovedIDs.contains($0.id) }
        let others = unclear.filter { !unapprovedIDs.contains($0.id) }
        let texts = [
            others.isEmpty ? nil : "Brewski can't tell for \(names(others)), because Homebrew has no "
                + "up-to-date information about \(others.count == 1 ? "it" : "them").",
            unapproved.isEmpty ? nil : "Brewski can't tell for \(names(unapproved)), because "
                + "\(unapproved.count == 1 ? "its source isn't" : "their sources aren't") approved on this Mac.",
        ].compactMap(\.self)
        return texts.isEmpty ? nil : texts.joined(separator: " ")
    }
}

extension PhasingOutReport.Entry {
    /// What it means for the copy that is here.
    public var explanation: String {
        switch stage {
        case .unavailable:
            "What is on this Mac keeps working for now. Homebrew won't update it any more"
                + (installed.updatesItself ? ", but it may still update itself" : "")
                + ". Once you uninstall it, you can't get it back from Homebrew."
        case .phasingOut:
            "It keeps working, and you can still install and update it until it becomes unavailable."
        }
    }

    /// What the person can do about it. Never suggests removing something that others need.
    /// - Parameter hasReplacement: Whether Homebrew suggests something that is worth trying.
    public func advice(hasReplacement: Bool) -> String {
        if let neededByText { return "\(neededByText) Leave it in place until nothing needs it any more." }
        if hasReplacement {
            return "Try what Homebrew suggests first. When you no longer need this one, you can uninstall it."
        }
        return "Look for something else that does the same. When you no longer need this one, you can uninstall it."
    }

    /// `nil` when nothing that is installed needs it, as far as Homebrew knows.
    public var neededByText: String? {
        guard !neededBy.isEmpty else { return nil }
        return "\(neededBy.map(\.displayName).asList) \(neededBy.count == 1 ? "needs" : "need") this, so it can't simply be removed."
    }
}
