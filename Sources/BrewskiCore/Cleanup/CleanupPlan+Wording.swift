extension CleanupKind {
    public var title: String {
        switch self {
        case .tools: "Tools nothing needs any more"
        case .files: "Old versions and downloads"
        }
    }

    /// What this is about, for before anything is known.
    public var explanation: String {
        switch self {
        case .tools: "Command-line tools that came along as extras, and that nothing you have installed needs now."
        case .files: "Older versions, old downloads and other things Homebrew left behind. Recent downloads stay."
        }
    }
}

extension CleanupPlan {
    /// How much there is, in one line.
    public var summary: String {
        guard !isEmpty else {
            return switch kind {
            case .tools: "None. Something still needs every extra."
            case .files: "None. Homebrew keeps recent downloads for a while, and those don't count."
            }
        }
        let size = bytes.flatMap { $0 > 0 ? "about \($0.asSize)" : nil }
        return switch (kind, size) {
        case (.tools, let size?): "\(count), \(size)."
        case (.tools, nil): "\(count)."
        case (.files, let size?): "\(count), \(size). Recent downloads stay."
        case (.files, nil): "\(count), hardly any space. Recent downloads stay."
        }
    }

    /// `3 command-line tools` or `14 things`.
    var count: String { kind.count(leftovers.count) }

    public var question: String {
        switch kind {
        case .tools: "Uninstall \(count)?"
        case .files: "Remove \(count)?"
        }
    }

    /// What someone should know before saying yes, most important first.
    public var consequences: [String] {
        let isOne = leftovers.count == 1
        let space = bytes.flatMap { $0 > 0 ? "This frees about \($0.asSize)." : nil }
        switch kind {
        case .tools:
            return [
                "\(isOne ? "This" : "These") came along as \(isOne ? "an extra" : "extras"), and nothing you installed with "
                    + "Homebrew needs \(isOne ? "it" : "them") any more. "
                    + "Something from elsewhere could still use \(isOne ? "it" : "them"). You can install \(isOne ? "it" : "them") again.",
                space,
                withOlderVersions.isEmpty ? nil : "An older version of \(withOlderVersions.asList) stays. You can uninstall that afterwards.",
            ].compactMap(\.self)
        case .files:
            return [
                space,
                "This can't be undone. The versions you use stay, and so do recent downloads.",
                unmentionedText,
                "Homebrew also tidies up a few small files of its own that it doesn't list, such as lock files.",
            ].compactMap(\.self)
        }
    }

    private var unmentionedText: String? {
        if mayHaveUnmentioned {
            return "Homebrew also removes downloads that nothing refers to any more, without listing them. "
                + "Brewski couldn't find out whether there are any."
        }
        return switch unmentionedCount {
        case 0: nil
        case 1: "Homebrew doesn't mention 1 of the downloads below, but removes it too."
        case let count: "Homebrew doesn't mention \(count) of the downloads below, but removes them too."
        }
    }

    /// The leftovers in groups, each with a title.
    public var groups: [(title: String, leftovers: [Leftover])] { leftovers.grouped }
}

extension CleanupKind {
    func count(_ count: Int) -> String {
        switch self {
        case .tools: count == 1 ? "1 command-line tool" : "\(count.formatted()) command-line tools"
        case .files: count == 1 ? "1 thing" : "\(count.formatted()) things"
        }
    }
}

extension [Leftover] {
    /// By kind, for lists. They have to be sorted by it.
    public var grouped: [(title: String, leftovers: [Leftover])] {
        chunked.map { kind, leftovers in
            let title = switch kind {
            case .tool: CleanupKind.tools.title
            case .oldVersion: "Old versions of tools"
            case .download: "Downloads"
            case .other: "Other leftovers"
            }
            return ("\(title) (\(leftovers.count.formatted()))", leftovers)
        }
    }

    private var chunked: [(Leftover.Kind, [Leftover])] {
        Dictionary(grouping: self, by: \.kind).sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}
