/// The answer of `brew cleanup --dry-run`.
///
/// As strict as `DryRun`, for the same reason: anything unexpected makes all of it `nil`. Every form
/// a line can have was looked up in `cleanup/*.rb` of Homebrew 7.0.23.
struct CleanupDryRun: Equatable {
    struct Entry: Hashable {
        let path: String
        var note: Leftover.Note?
        var fileCount: Int?
        var bytes: Int64?
        var extent = Leftover.Extent.everything
    }

    let entries: [Entry]
    /// About how much space it frees, as Homebrew adds it up. 0 if it doesn't say, which it does when it is nothing.
    let bytes: Int64

    /// - Parameter lines: What it wrote to standard output.
    init?(_ lines: [String]) {
        var entries: [Entry] = []
        var total: Int64?
        /// Parts of Homebrew itself, which are given without the folder it is in.
        var ownParts: [String] = []
        var isLookingUp = false
        var seen: Set<Entry> = []
        // Homebrew can come across the same link twice.
        func add(_ entry: Entry) {
            if seen.insert(entry).inserted { entries.append(entry) }
        }
        for line in lines where !line.allSatisfy(\.isWhitespace) {
            // The total comes last.
            guard total == nil else { return nil }
            if line.hasPrefix("==> Downloading ") || line.hasPrefix("==> Fetching ") {
                // Not part of the answer, and neither are the lines below it.
                isLookingUp = true
                continue
            }
            if let path = Self.path(line, after: "Would remove (broken link): ") {
                add(Entry(path: String(path), note: .brokenLink))
            } else if let path = Self.path(line, after: "Would remove (empty directory): ") {
                add(Entry(path: String(path), note: .emptyFolder))
            } else if let rest = Self.path(line, after: "Would remove: ") {
                guard let entry = Self.entry(rest) else { return nil }
                add(entry)
            } else if let match = line.wholeMatch(of: /Would prune (\d+) files? from: (\/.+)/), let count = Int(match.1) {
                add(Entry(path: String(match.2), fileCount: count, extent: .oldFiles))
            } else if let match = line.wholeMatch(of: /Would remove (Library\/Homebrew\/vendor\/.+?)\/?/) {
                ownParts.append(String(match.1))
            } else if let match = line.wholeMatch(
                of: /==> This operation would free approximately ([0-9.]+)([KMG]?B) of disk space\./) {
                guard let bytes = BrewSize.bytes(match.1, match.2) else { return nil }
                total = bytes
            } else if isLookingUp, !line.hasPrefix("Would"), !line.hasPrefix("==> ") {
                continue
            } else {
                return nil
            }
            isLookingUp = false
        }

        if !ownParts.isEmpty {
            // Homebrew only does this along with an older Ruby of its own, and that has the whole path.
            let marker = "/Library/Homebrew/vendor/portable-ruby/"
            guard let end = entries.lazy.compactMap({ $0.path.firstRange(of: marker)?.lowerBound }).first,
                  let path = entries.first(where: { $0.path.contains(marker) })?.path
            else { return nil }
            ownParts.forEach { add(Entry(path: path[..<end] + "/" + $0)) }
        }
        // Without its total, the end is missing. And a total of nothing means that something is.
        if total == nil, entries.contains(where: { ($0.bytes ?? 0) > 0 }) { return nil }
        if total != nil, entries.isEmpty { return nil }
        self.entries = entries
        bytes = total ?? 0
    }

    /// What follows these words, if that is a whole path.
    private static func path(_ line: String, after words: String) -> Substring? {
        guard line.hasPrefix(words) else { return nil }
        let rest = line.dropFirst(words.count)
        return rest.hasPrefix("/") && rest.count > 1 ? rest : nil
    }

    /// `/path (2 files, 3KB)` or `/path (3KB)`. The path can have brackets too. There can be thousands
    /// of these, so the pattern is only for the short part at the end.
    private static func entry(_ text: Substring) -> Entry? {
        guard let start = text.ranges(of: " (").last,
              let match = text[start.upperBound...].wholeMatch(of: /(?:([0-9,]+) files, )?([0-9.]+)([KMG]?B)\)/),
              let bytes = BrewSize.bytes(match.2, match.3) else { return nil }
        let count = match.1.flatMap { Int($0.replacing(",", with: "")) }
        guard count != nil || match.1 == nil else { return nil }
        return Entry(path: String(text[..<start.lowerBound]), fileCount: count, bytes: bytes)
    }
}

/// The answer of `brew autoremove --dry-run`. Just as strict.
struct UnneededTools: Equatable {
    private(set) var names: [String] = []

    init?(_ lines: [String]) {
        var expected: Int?
        for line in lines where !line.allSatisfy(\.isWhitespace) {
            if expected == nil, let match = line.wholeMatch(of: /==> Would autoremove (\d+) unneeded formulae?:/) {
                expected = Int(match.1)
            } else if expected != nil, line.wholeMatch(of: /[^\s=]\S*/) != nil {
                names.append(line)
            } else {
                return nil
            }
        }
        guard names.count == expected ?? 0, Set(names).count == names.count else { return nil }
    }
}
