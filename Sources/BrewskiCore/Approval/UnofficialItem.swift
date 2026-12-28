/// The name of an unofficial source, which Homebrew calls a tap. For example `someone/tools`.
///
/// These names come out of Homebrew's output and end up in commands. So only letters, digits and a few
/// signs are accepted, and nothing that starts with a dash and could be taken for an option.
public struct SourceName: Hashable, Sendable, CustomStringConvertible {
    public let text: String

    public init?(_ text: String) {
        guard let match = text.wholeMatch(of: /([A-Za-z0-9][A-Za-z0-9_.\-]{0,99})\/[A-Za-z0-9][A-Za-z0-9_.\-]{0,99}/),
              // Those are Homebrew's own. One that isn't approved only pretends to be.
              match.1.lowercased() != "homebrew"
        else { return nil }
        self.text = text
    }

    public var description: String { text }

    /// Homebrew makes no difference between capitals and small letters here.
    func isSame(as other: String) -> Bool { text.lowercased() == other.lowercased() }
}

/// One app or command-line tool from an unofficial source, by its full name: `someone/tools/thing`.
/// As strict as `SourceName`, for the same reason.
public struct UnofficialItem: Hashable, Sendable {
    public let kind: CatalogItem.Kind
    public let source: SourceName
    /// Without the source.
    public let name: String

    public var fullName: String { "\(source.text)/\(name)" }
    public var id: CatalogItem.ID { .init(kind: kind, token: fullName) }

    public init?(_ kind: CatalogItem.Kind, _ fullName: String) {
        let parts = fullName.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3, let source = SourceName("\(parts[0])/\(parts[1])"),
              parts[2].wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9_.@+\-]{0,199}/) != nil
        else { return nil }
        self.kind = kind
        self.source = source
        name = String(parts[2])
    }

    public init?(_ id: CatalogItem.ID) { self.init(id.kind, id.token) }

    /// Reads the line in which Homebrew refuses something, such as
    /// `Error: Refusing to load formula someone/tools/thing from untrusted tap someone/tools.`
    init?(refusal line: String) {
        guard let match = line.wholeMatch(of: /(?:.*\s)?Refusing to load (formula|cask) (\S+) from untrusted tap (\S+?)\.?\s*/),
              let item = UnofficialItem(match.1 == "cask" ? .app : .commandLineTool, String(match.2)),
              // What is approved has to be what it is about.
              item.source.text == match.3
        else { return nil }
        self = item
    }
}
