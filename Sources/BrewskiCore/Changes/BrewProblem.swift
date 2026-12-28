import Foundation

/// A problem Brewski knows by what Homebrew printed about it, for any kind of command.
///
/// To add one: a case, a rule in `rules`, and its words. What isn't recognised is never hidden:
/// `init` gives `nil` and Homebrew's own error is shown.
public enum BrewProblem: Hashable, Sendable {
    /// Something had to run as administrator.
    case needsPassword
    /// Something Homebrew didn't put there is in the way, for example `/Applications/Keka.app`.
    case alreadyThere(path: String)
    /// The source isn't approved on this Mac, or not even known.
    case unofficialSource
    /// The download isn't the file Homebrew expected.
    case downloadChanged
    /// No server was reached at all.
    case noConnection
    case downloadFailed
    /// Homebrew on this Mac has never heard of it.
    case notFound

    public init?(in output: BrewOutput) {
        for rule in Self.rules {
            for line in output.lines {
                if let problem = rule(line) {
                    self = problem
                    return
                }
            }
        }
        return nil
    }

    /// The first rule that fits any line wins, so the most telling ones come first.
    private static let rules: [@Sendable (String) -> BrewProblem?] = [
        // What `sudo` says without a terminal, and Homebrew when it may not use `sudo`.
        contains(
            ["a terminal is required to read the password", "sudo: a password is required", "sudo: no tty present",
             "but sudo is unavailable"],
            .needsPassword
        ),
        { line in
            line.firstMatch(of: /It seems there is already an? .+ at '(.+)'/).map { .alreadyThere(path: String($0.1)) }
        },
        contains(["from untrusted tap", "This command requires the tap "], .unofficialSource),
        contains(["reports different checksum", "SHA-256 mismatch", "SHA256 mismatch"], .downloadChanged),
        { line in
            // Name not found, no connection, timed out.
            line.contains(/curl: \((6|7|28)\)/) ? .noConnection : nil
        },
        contains(
            ["Download failed", "Failed to download resource", "curl: ("],
            .downloadFailed
        ),
        contains(["No available formula with the name", "No Cask with this name exists"], .notFound),
    ]

    private static func contains(_ texts: [String], _ problem: BrewProblem) -> @Sendable (String) -> BrewProblem? {
        { line in texts.contains(where: line.contains) ? problem : nil }
    }

    /// What is wrong, in a sentence or two. Says nothing about what became of the command.
    public var explanation: String {
        switch self {
        case .needsPassword:
            "This needs the admin password, and Brewski can't ask for that yet."
        case .alreadyThere(let path):
            "There is already something at \(path) that Homebrew didn't put there, and Brewski won't replace it."
        case .unofficialSource:
            "This comes from an unofficial source that isn't approved on this Mac. Brewski can't approve sources yet."
        case .downloadChanged:
            "The download isn't the file Homebrew expected, so it wasn't used."
        case .noConnection:
            "Homebrew couldn't reach the server it downloads from."
        case .downloadFailed:
            "The download didn't work."
        case .notFound:
            "Homebrew on this Mac doesn't know this one. Its list may be older than the one Brewski shows."
        }
    }

    /// What someone can do about it, if there is anything.
    public var advice: String? {
        switch self {
        case .noConnection: "Check your internet connection, then try again."
        case .downloadChanged, .downloadFailed: "Try again later. If it keeps happening, the problem is with the download itself."
        case .needsPassword, .alreadyThere, .unofficialSource, .notFound: nil
        }
    }
}

extension BrewOutput {
    /// The line that says best what went wrong: Homebrew's first error, or else the last thing it said.
    public var mainError: String? {
        if let error = lines.first(where: { $0.hasPrefix("Error: ") }) {
            return String(error.dropFirst("Error: ".count))
        }
        return lines.last { !$0.allSatisfy(\.isWhitespace) }
    }

    /// `mainError` as a sentence, for when Brewski has no words of its own.
    var quote: String {
        "Homebrew says: “\(mainError ?? "nothing at all")”."
    }
}
