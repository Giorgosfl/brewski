import Foundation

/// The answer of `brew install --dry-run`, cut into its parts. `brew upgrade --dry-run` uses the
/// same headings.
///
/// Strict on purpose. People decide with this what happens to their Mac, so anything unexpected
/// makes the whole answer `nil` and not just a part of it. Homebrew's own words are shown then.
struct DryRun: Equatable {
    enum Verb: String { case install, upgrade }

    enum Subject: Equatable {
        /// What was asked for.
        case requested
        /// What it needs.
        case dependencies
        /// What is already there and needs it.
        case dependents
    }

    struct Part: Equatable {
        let name: String
        /// Only given for command-line tools.
        var version: String?
        /// The version that is there now, if this replaces it.
        var oldVersion: String?
        /// Of its own download, for example `2.4MB`. Only for tools, and only when Homebrew knows it.
        var size: String?
    }

    struct Section: Equatable {
        let verb: Verb
        let subject: Subject
        let parts: [Part]
    }

    private(set) var sections: [Section] = []
    /// Tools that have no ready-made download, so they are built on this Mac.
    private(set) var builtFromSource: [String] = []

    var isEmpty: Bool { sections.isEmpty && builtFromSource.isEmpty }

    func parts(_ verb: Verb, _ subject: Subject) -> [Part] {
        sections.filter { $0.verb == verb && $0.subject == subject }.flatMap(\.parts)
    }

    /// - Parameters:
    ///   - lines: What it wrote to standard output. Warnings don't belong in here.
    ///   - kind: What it was asked about, because the answer has another form for each.
    init?(_ lines: [String], about kind: CatalogItem.Kind) {
        var heading: Heading?
        var body: [String] = []
        for line in lines + ["==> "] {
            guard line.hasPrefix("==> ") else {
                body.append(line)
                continue
            }
            guard add(body.filter { !$0.allSatisfy(\.isWhitespace) }, under: heading, kind) else { return nil }
            body = []
            guard line != "==> " else { break }
            guard let next = Heading(line.dropFirst(4)) else { return nil }
            heading = next
        }
    }

    private mutating func add(_ lines: [String], under heading: Heading?, _ kind: CatalogItem.Kind) -> Bool {
        switch heading {
        case nil:
            // Something before the first heading.
            return lines.isEmpty
        case .download:
            return true
        case .change(let verb, let subject, let count):
            let parts = switch kind {
            case .commandLineTool:
                // A line each, with the version.
                lines.compactMap(Self.part)
            case .app:
                // Only names, on one line. So is everything an app needs, tools included.
                lines.flatMap { $0.split(whereSeparator: \.isWhitespace) }.map { Part(name: String($0)) }
            }
            guard parts.count == count, kind == .app || lines.count == count else { return false }
            sections.append(Section(verb: verb, subject: subject, parts: parts))
            return true
        case .sourceBuilds(let count):
            builtFromSource += lines.map { $0.trimmingCharacters(in: .whitespaces) }
            return lines.count == count
        }
    }

    /// `name version`, `name old -> new`, either of them followed by `(size)`.
    private static func part(_ line: String) -> Part? {
        let pattern = /\s*(\S+)\s+([^\s()]+)(?:\s+->\s+([^\s()]+))?(?:\s+\(([0-9.]+\s?[A-Za-z]+)\))?\s*/
        guard let match = line.wholeMatch(of: pattern) else { return nil }
        return Part(
            name: String(match.1),
            version: String(match.3 ?? match.2),
            oldVersion: match.3 == nil ? nil : String(match.2),
            size: match.4.map(String.init)
        )
    }

    private enum Heading {
        case change(Verb, Subject, count: Int)
        case sourceBuilds(count: Int)
        /// Homebrew looking something up. Not part of the answer.
        case download

        init?(_ text: Substring) {
            if text.hasPrefix("Downloading ") || text.hasPrefix("Fetching ") {
                self = .download
            } else if let match = text.wholeMatch(of: /Would (install|upgrade) (\d+) ([a-z]+)\b.*:/),
                      let verb = Verb(rawValue: String(match.1)), let count = Int(match.2) {
                switch match.3 {
                case "formula", "formulae", "cask", "casks": self = .change(verb, .requested, count: count)
                case "dependency", "dependencies": self = .change(verb, .dependencies, count: count)
                case "dependent", "dependents": self = .change(verb, .dependents, count: count)
                default: return nil
                }
            } else if let match = text.wholeMatch(of: /(\d+) homebrew\/core formulae? that would build from source/),
                      let count = Int(match.1) {
                self = .sourceBuilds(count: count)
            } else {
                return nil
            }
        }
    }
}
