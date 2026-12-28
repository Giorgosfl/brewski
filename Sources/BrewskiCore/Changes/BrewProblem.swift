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
    /// Something else that is installed needs it. These are Homebrew's own names.
    case neededBy([String])
    /// Held at its version, which Homebrew calls pinned. It then neither updates nor uninstalls it.
    case held
    case notInstalled
    /// macOS keeps other apps out of `/Applications`.
    case needsAppManagement
    /// macOS keeps apps out of some folders with other apps' data.
    case needsDiskAccess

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
        { line in
            line.firstMatch(of: /because (?:it is|they are) required (?:by|to build) (.+), which (?:is|are) currently installed/)
                .map { .neededBy(names(in: $0.1)) }
        },
        contains(["is pinned. You must unpin it"], .held),
        { line in line.contains(/No such keg: |Cask '.+' is not installed/) ? .notInstalled : nil },
        contains(["does not have App Management permissions"], .needsAppManagement),
        contains(["Please enable Full Disk Access"], .needsDiskAccess),
    ]

    /// Homebrew writes `a`, `a and b` or `a, b and c`.
    private static func names(in list: Substring) -> [String] {
        list.replacing(" and ", with: ", ").split(separator: ", ").map(String.init)
    }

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
        case .neededBy(let names):
            "It is still needed by \(names.asList)."
        case .held:
            "It is held at its current version, and Homebrew leaves held items alone."
        case .notInstalled:
            "Homebrew says it isn't installed."
        case .needsAppManagement:
            "macOS doesn't let Brewski remove apps yet."
        case .needsDiskAccess:
            "macOS doesn't let Brewski remove some of the files."
        }
    }

    /// What someone can do about it, if there is anything.
    public var advice: String? {
        switch self {
        case .noConnection: "Check your internet connection, then try again."
        case .downloadChanged, .downloadFailed: "Try again later. If it keeps happening, the problem is with the download itself."
        case .held: "Release the hold first. Brewski can't do that yet."
        case .needsAppManagement:
            "Allow Brewski in System Settings, under Privacy & Security, App Management. Then try again."
        case .needsDiskAccess:
            "Allow Brewski in System Settings, under Privacy & Security, Full Disk Access. Then try again."
        case .needsPassword, .alreadyThere, .unofficialSource, .notFound, .neededBy, .notInstalled: nil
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
