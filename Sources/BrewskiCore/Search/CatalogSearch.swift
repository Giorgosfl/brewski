import Foundation

/// Finds and ranks catalog items.
///
/// Making one prepares the text of every item, which is the slow part. Keep it for as long
/// as the catalog stays the same, so each search only has to compare.
public struct CatalogSearch: Sendable {
    private let items: [CatalogItem]
    private let entries: [Entry]

    public init(_ items: [CatalogItem]) {
        self.items = items
        entries = items.map(Entry.init)
    }

    /// The items to show, best match first: exact name, names starting with the text, names
    /// containing it, then matches that need the description. Items in the same group keep
    /// the order of the catalog, and so does everything when there is no text.
    ///
    /// Throws `CancellationError` if the current task is cancelled.
    public func results(matching text: String, filter: CatalogFilter) throws -> [CatalogItem] {
        guard let query = Query(text) else {
            return items.filter { filter.includes($0.kind) }
        }
        var groups = [[Int]](repeating: [], count: Rank.allCases.count)
        for index in entries.indices {
            if index.isMultiple(of: 512) { try Task.checkCancellation() }
            guard filter.includes(items[index].kind), let rank = entries[index].rank(for: query) else { continue }
            groups[rank.rawValue].append(index)
        }
        return groups.joined().map { items[$0] }
    }
}

/// How well an item matches, best first.
private enum Rank: Int, CaseIterable {
    case exactName, nameStart, insideName, description
}

/// What was typed, ready to compare.
private struct Query {
    /// All of it, to compare with whole names.
    let phrase: [UInt8]
    /// Each has to be found somewhere in an item.
    let words: [[UInt8]]

    /// `nil` when there is nothing to search for.
    init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = trimmed.split(whereSeparator: \.isWhitespace).map { plainText(String($0)) }.filter { !$0.isEmpty }
        guard !all.isEmpty else { return nil }
        // A dash between words ("foo - bar") says nothing about what to look for.
        let meaningful = all.filter { $0 != [wordBreak] }
        phrase = plainText(trimmed)
        words = meaningful.isEmpty ? all : meaningful
    }
}

/// The searchable text of one item.
private struct Entry {
    /// Token, display name and description, one per line. `plainText` never contains a
    /// line break, so a match can't run from one into the next.
    private let text: [UInt8]
    private let token: Range<Int>
    private let name: Range<Int>

    init(_ item: CatalogItem) {
        var text = plainText(item.token)
        token = 0..<text.count
        text.append(lineBreak)
        let nameStart = text.count
        text += plainText(item.displayName)
        name = nameStart..<text.count
        text.append(lineBreak)
        text += plainText(item.summary ?? "")
        self.text = text
    }

    func rank(for query: Query) -> Rank? {
        text.withUnsafeBytes { text in
            var allInName = true
            for word in query.words {
                // The first place it is found. The names come first, so if this is past
                // them, the word is only in the description.
                guard let position = Self.position(of: word, in: text) else { return nil }
                if position >= name.upperBound { allInName = false }
            }
            guard allInName else { return .description }

            let names = [token, name].lazy.map { text[$0] }
            if names.contains(where: { $0.elementsEqual(query.phrase) }) { return .exactName }
            if names.contains(where: { $0.starts(with: query.phrase) }) { return .nameStart }
            return .insideName
        }
    }

    private static func position(of word: [UInt8], in text: UnsafeRawBufferPointer) -> Int? {
        guard let start = text.baseAddress,
            let match = memmem(start, text.count, word, word.count)
        else { return nil }
        return UnsafeRawPointer(match) - start
    }
}

private let lineBreak = UInt8(ascii: "\n")
private let wordBreak = UInt8(ascii: "-")

/// Text without the differences a search should ignore: case, accents, and whether words are
/// separated by spaces, dashes or underscores ("Visual Studio Code" is `visual-studio-code`).
private func plainText(_ original: String) -> [UInt8] {
    var string = original
    if !string.utf8.allSatisfy({ $0 < 0x80 }) {
        string = string.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        // Letters that aren't an accent on top of another one, such as ø and ß, and curly quotes.
        string = string.applyingTransform(StringTransform("Latin-ASCII"), reverse: false) ?? string
    }
    var result: [UInt8] = []
    result.reserveCapacity(string.utf8.count)
    for byte in string.utf8 {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"):
            result.append(byte + 32)
        case UInt8(ascii: " "), 0x09...0x0D, UInt8(ascii: "-"), UInt8(ascii: "_"):
            if result.last != wordBreak { result.append(wordBreak) }
        default:
            result.append(byte)
        }
    }
    return result
}
