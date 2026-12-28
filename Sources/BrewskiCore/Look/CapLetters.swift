/// The letters on an item's bottle cap.
public enum CapLetters {
    public static func of(_ item: CatalogItem) -> String {
        switch item.kind {
        case .app: app(named: item.displayName, token: item.token)
        case .commandLineTool: tool(item.token)
        }
    }

    /// One letter, or two for a long name of several words. The maker's name in front doesn't
    /// count: Mozilla Firefox is an F. It does if it is also in Homebrew's own name for the app.
    static func app(named name: String, token: String) -> String {
        var words = name.split { $0 == " " || $0 == "@" || $0 == "-" }.filter { $0.contains(where: isSign) }
        let token = token.lowercased()
        if let own = words.firstIndex(where: { token.hasPrefix($0.lowercased()) }) {
            words = Array(words[own...])
        }
        let initials = words.compactMap { $0.first(where: isSign) }
        guard let first = initials.first else { return tool(token) }
        let isLong = words.reduce(words.count - 1) { $0 + $1.count } > 9
        return (isLong && initials.count > 1 ? "\(first)\(initials[1])" : "\(first)").uppercased()
    }

    /// The first two signs, in small letters like the names of tools themselves.
    static func tool(_ token: String) -> String {
        // Those from an unofficial source have it in front: `someone/tools/thing`.
        let name = token.split(separator: "/").last ?? ""
        let letters = name.filter(isSign).prefix(2)
        return letters.isEmpty ? "?" : letters.lowercased()
    }

    private static func isSign(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }
}
