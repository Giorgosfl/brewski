/// A version that is nothing but numbers, such as `3.5.1`. Only those can be compared with certainty.
struct ReleaseNumber: Hashable, Comparable, Sendable, CustomStringConvertible {
    /// Without zeros at the end, so `3.5` and `3.5.0` are the same.
    private let parts: [Int]
    /// As it was written, without the `v` in front.
    let description: String

    /// `nil` for anything else, such as `1.1.1w`, `3.0-rc1` or `HEAD-1a2b3c4`.
    init?(_ text: some StringProtocol) {
        let plain = text.first == "v" || text.first == "V" ? String(text.dropFirst()) : String(text)
        let pieces = plain.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = pieces.compactMap { piece in
            piece.utf8.allSatisfy { (48...57).contains($0) } ? Int(piece) : nil
        }
        guard !pieces.isEmpty, numbers.count == pieces.count else { return nil }
        // A commit can happen to have only digits. Nothing real has a number this long on its own,
        // except a date.
        guard pieces.count > 1 || plain.count < 7 || (plain.count == 8 && (19...20).contains(numbers[0] / 1_000_000))
        else { return nil }
        parts = Array(numbers.reversed().drop { $0 == 0 }.reversed())
        description = plain
    }

    /// For a version as Homebrew writes it, which can end in a revision: `26.15.1_2`.
    init?(homebrew version: String) {
        let pieces = version.split(separator: "_", omittingEmptySubsequences: false)
        guard let first = pieces.first, pieces.count == 1 || (pieces.count == 2 && Int(pieces[1]) != nil) else { return nil }
        self.init(first)
    }

    static func == (one: Self, other: Self) -> Bool { one.parts == other.parts }
    static func < (one: Self, other: Self) -> Bool { one.parts.lexicographicallyPrecedes(other.parts) }
    func hash(into hasher: inout Hasher) { hasher.combine(parts) }

    private func part(_ index: Int) -> Int { index < parts.count ? parts[index] : 0 }

    /// How many numbers from the start are the same. More means more closely related.
    func sharedStart(with other: Self) -> Int {
        let length = max(parts.count, other.parts.count)
        return (0..<length).first { part($0) != other.part($0) } ?? length
    }

    /// Whether what was in `earlier` must be in this one too.
    ///
    /// Not simply every lower number. `3.1.7` can come out after `3.2.0`, as a repair for people who
    /// stay with `3.1`, and says nothing about `3.2.0`. A lower number only counts if it is on the
    /// way to this one: `3.1.7` for `3.1.8`, and `3.1.0` for `3.2.0`.
    func comesAfter(_ earlier: Self) -> Bool {
        guard earlier <= self else { return false }
        let fork = sharedStart(with: earlier)
        return earlier.parts.dropFirst(fork + 1).allSatisfy { $0 == 0 }
    }
}
