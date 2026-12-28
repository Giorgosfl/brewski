import Foundation

/// What Homebrew on this Mac knows about an unofficial source.
public struct SourceDetails: Hashable, Sendable {
    public let name: SourceName
    /// `false` once the source was removed. Then there is nothing to approve either.
    public let isHere: Bool
    /// Where it really comes from, without any password that was in it. `nil` if Homebrew has no address
    /// for it, for example because it was made on this Mac.
    public let address: String?
    /// Everything from it is approved, now and in the future. Brewski never does that.
    public let isApprovedAsWhole: Bool

    init(name: SourceName, isHere: Bool, address: String?, isApprovedAsWhole: Bool) {
        self.name = name
        self.isHere = isHere
        self.address = address
        self.isApprovedAsWhole = isApprovedAsWhole
    }

    /// Whether the address is the one that belongs to the name. Anyone can use any name for a source at
    /// another address, so then the name says nothing about who is behind it.
    public var isAtUsualAddress: Bool {
        let parts = name.text.split(separator: "/")
        return address.map(Self.plain) == "github.com/\(parts[0])/homebrew-\(parts[1])".lowercased()
    }

    /// Who is behind it, as far as the address tells: the account on GitHub or the website.
    public var owner: String? {
        guard let address else { return nil }
        let parts = Self.plain(address).split(separator: "/")
        guard let host = parts.first, !address.hasPrefix("/"), !address.lowercased().hasPrefix("file:") else { return nil }
        // As it is written, and not in small letters.
        guard host == "github.com", parts.count > 1, let range = address.range(of: parts[1], options: .caseInsensitive)
        else { return String(host) }
        return "\(address[range]) on GitHub"
    }

    /// Without what makes no difference: `https://github.com/a/b.git` and `git@github.com:a/b` are the same.
    static func plain(_ address: String) -> String {
        var text = Substring(address.lowercased())
        let hasScheme = text.contains("://")
        if let scheme = text.firstRange(of: "://") { text = text[scheme.upperBound...] }
        if let at = text.firstIndex(of: "@"), !text[..<at].contains("/") { text = text[text.index(after: at)...] }
        var plain = String(text)
        if !hasScheme, let colon = plain.firstIndex(of: ":") { plain.replaceSubrange(colon...colon, with: "/") }
        while plain.hasSuffix("/") { plain.removeLast() }
        if plain.hasSuffix(".git") { plain.removeLast(4) }
        return plain
    }
}

extension SourceDetails {
    /// Asks Homebrew. Only reads.
    /// - Returns: `nil` if there is no usable answer about all of them.
    static func read(_ names: [SourceName], using runner: BrewRunner) async -> [SourceDetails]? {
        let reading = await runner.read(.about(names))
        guard reading.outcome == .succeeded, !reading.isCutShort,
              let answer = try? JSONDecoder().decode(JSONValue.self, from: reading.data).list
        else { return nil }
        let found = names.compactMap { name in
            answer.first { $0["name"]?.text.map(name.isSame) == true }.flatMap { SourceDetails(name, $0) }
        }
        return found.count == names.count ? found : nil
    }

    private init?(_ name: SourceName, _ entry: JSONValue) {
        guard let isHere = entry["installed"]?.flag else { return nil }
        var address: String?
        if let remote = entry["remote"]?.text, !remote.isEmpty {
            guard let shown = Self.withoutPassword(remote) else { return nil }
            address = shown
        }
        self.init(name: name, isHere: isHere, address: address, isApprovedAsWhole: entry["trusted"]?.flag == true)
    }

    /// `nil` if it can't be shown in a way that nobody misreads.
    private static func withoutPassword(_ remote: String) -> String? {
        guard remote.count <= 300, remote.utf8.allSatisfy({ (0x20...0x7E).contains($0) }) else { return nil }
        // Up to the last @ before the path: that is where the name and password end.
        return remote.replacing(/:\/\/[^\/]*@/, with: "://")
    }
}

extension BrewCommand {
    /// What Homebrew knows about these sources, as JSON. Asks nothing on the internet.
    static func about(_ sources: [SourceName]) -> BrewCommand {
        BrewCommand(["tap-info", "--json"] + sources.map(\.text), environment: [
            "HOMEBREW_NO_AUTO_UPDATE": "1",
            // Otherwise it asks GitHub about each of them.
            "HOMEBREW_NO_GITHUB_API": "1",
        ])
    }

    /// Everything that is approved on this Mac, as JSON. Without names it only reads.
    static let approvals = BrewCommand(["trust", "--json=v1"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])

    /// Approves this one thing, and nothing else from its source.
    static func approve(_ item: UnofficialItem) -> BrewCommand {
        BrewCommand(["trust", item.kind.brewOption, item.fullName], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
    }

    static func withdrawApproval(of item: UnofficialItem) -> BrewCommand {
        BrewCommand(["untrust", item.kind.brewOption, item.fullName], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
    }

    /// For everything from a source, including what was approved one by one.
    static func withdrawApproval(of source: SourceName) -> BrewCommand {
        BrewCommand(["untrust", "--tap", source.text], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
    }
}
