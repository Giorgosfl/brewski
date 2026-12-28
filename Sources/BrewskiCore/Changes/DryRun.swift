import Foundation

/// The answer of `brew install --dry-run` or `brew upgrade --dry-run`, cut into its parts.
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

    /// Something Homebrew advises against, or no longer offers at all.
    struct Discontinued: Equatable {
        let name: String
        let isDisabled: Bool
    }

    private(set) var sections: [Section] = []
    /// Things that would get a newer version if they weren't held.
    private(set) var held: [Part] = []
    private(set) var discontinued: [Discontinued] = []
    /// Tools that have no ready-made download, so they are built on this Mac.
    private(set) var builtFromSource: [String] = []

    /// Whether nothing would change.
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
        case .change(let verb, let subject, let count, let hasVersions):
            // Installing an app gives only names, on one line. So is everything it needs, tools included.
            let namesOnly = kind == .app && !hasVersions
            let parts = namesOnly
                ? lines.flatMap { $0.split(whereSeparator: \.isWhitespace) }.map { Part(name: String($0)) }
                : lines.compactMap(Self.part)
            guard parts.count == count, namesOnly || lines.count == count else { return false }
            sections.append(Section(verb: verb, subject: subject, parts: parts))
            return true
        case .held(let count):
            let found = lines.compactMap(Self.part)
            held += found
            return found.count == count && lines.count == count
        case .discontinued(let count):
            let found = lines.compactMap(Self.discontinued)
            discontinued += found
            return found.count == count && lines.count == count
        case .cleanup:
            // Old versions of what is updated. The question says that those go.
            return lines.allSatisfy { $0.hasPrefix("Would remove: ") }
        case .sourceBuilds(let count):
            builtFromSource += lines.map { $0.trimmingCharacters(in: .whitespaces) }
            return lines.count == count
        }
    }

    /// `name version`, `name old -> new`, either of them followed by `(size)`.
    private static func part(_ line: String) -> Part? {
        // The words are for tools that are built from the newest code.
        let pattern = /\s*(\S+)\s+([^\s()]+)(?:\s+->\s+(latest HEAD|[^\s()]+))?(?:\s+\(([0-9.]+\s?[A-Za-z]+)\))?\s*/
        guard let match = line.wholeMatch(of: pattern) else { return nil }
        return Part(
            name: String(match.1),
            version: String(match.3 ?? match.2),
            oldVersion: match.3 == nil ? nil : String(match.2),
            size: match.4.map(String.init)
        )
    }

    /// `name (deprecated)` or `name (disabled)`.
    private static func discontinued(_ line: String) -> Discontinued? {
        guard let match = line.wholeMatch(of: /\s*(\S+) \((deprecated|disabled)\)\s*/) else { return nil }
        return Discontinued(name: String(match.1), isDisabled: match.2 == "disabled")
    }

    private enum Heading {
        /// - Parameter hasVersions: Whether each is on a line of its own with its version, also for apps.
        case change(Verb, Subject, count: Int, hasVersions: Bool)
        case held(count: Int)
        case discontinued(count: Int)
        case cleanup
        case sourceBuilds(count: Int)
        /// Homebrew looking something up. Not part of the answer.
        case download

        init?(_ text: Substring) {
            if text.hasPrefix("Downloading ") || text.hasPrefix("Fetching ") {
                self = .download
            } else if let match = text.wholeMatch(of: /Would upgrade (\d+) (?:requested )?outdated packages?:?/),
                      let count = Int(match.1) {
                // What `upgrade` says. The rest is from `install`, and partly from both.
                self = .change(.upgrade, .requested, count: count, hasVersions: true)
            } else if let match = text.wholeMatch(of: /Would upgrade (\d+) dependents?/), let count = Int(match.1) {
                self = .change(.upgrade, .dependents, count: count, hasVersions: true)
            } else if let match = text.wholeMatch(of: /Would (install|upgrade) (\d+) ([a-z]+)\b.*:/),
                      let verb = Verb(rawValue: String(match.1)), let count = Int(match.2) {
                let subject: Subject
                switch match.3 {
                case "formula", "formulae", "cask", "casks": subject = .requested
                case "dependency", "dependencies": subject = .dependencies
                case "dependent", "dependents": subject = .dependents
                default: return nil
                }
                self = .change(verb, subject, count: count, hasVersions: false)
            } else if let match = text.wholeMatch(of: /(\d+) Pinned (?:formulae?|casks?)/), let count = Int(match.1) {
                self = .held(count: count)
            } else if let match = text.wholeMatch(of: /(\d+) Deprecated or disabled packages?/), let count = Int(match.1) {
                self = .discontinued(count: count)
            } else if text == "Would `brew cleanup`" {
                self = .cleanup
            } else if let match = text.wholeMatch(of: /(\d+) homebrew\/core formulae? that would build from source/),
                      let count = Int(match.1) {
                self = .sourceBuilds(count: count)
            } else {
                return nil
            }
        }
    }
}
