import Foundation

/// What Homebrew said, as text to paste somewhere: with what was run and the versions, so someone else
/// can make sense of it, and without what is nobody's business.
public struct CopyableWords: Sendable {
    /// What was being done, such as "Install Firefox".
    let title: String
    let report: JobReport?
    let commands: [String]
    let output: BrewOutput

    public init(_ title: String, report: JobReport?, commands: [String], output: BrewOutput) {
        self.title = title
        self.report = report
        self.commands = commands
        self.output = output
    }

    public init(_ title: String, _ trouble: Trouble) {
        self.init(title, report: trouble.report, commands: trouble.words.commands, output: trouble.words)
    }

    @MainActor public init(_ job: BrewJob) {
        self.init(
            job.title, report: job.report ?? job.outcome.flatMap { JobReport(causeOf: $0, job.output) },
            commands: [job.command.text], output: job.output)
    }

    /// - Parameter privacy: What to leave out.
    public func text(versions: Versions, privacy: Privacy = .current) -> String {
        var parts = [title]
        if let report { parts.append(report.message) }
        parts.append(
            (commands.map { "Command: \($0)" } + versions.lines).joined(separator: "\n"))
        var said = output.isEmpty ? "Nothing was printed." : output.text
        if output.omittedLineCount > 0 {
            said = "(The first \(output.omittedLineCount) lines weren't kept.)\n" + said
        }
        parts.append("Output:\n" + said)
        return privacy.clean(parts.joined(separator: "\n\n")) + "\n"
    }
}

/// Of everything that has a part in it.
public struct Versions: Hashable, Sendable {
    /// `nil` if Homebrew hasn't said it.
    let homebrew: String?
    let macOS: String
    let brewski: String?

    init(homebrew: String?, macOS: String, brewski: String?) {
        self.homebrew = homebrew
        self.macOS = macOS
        self.brewski = brewski
    }

    /// Those of this Mac and this app.
    public init(homebrew: String?) {
        self.init(
            homebrew: homebrew,
            macOS: ProcessInfo.processInfo.operatingSystemVersionString.replacing("Version ", with: ""),
            brewski: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }

    private static var processor: String {
        #if arch(arm64)
            "Apple silicon"
        #else
            "Intel"
        #endif
    }

    fileprivate var lines: [String] {
        [
            "Homebrew: \(homebrew ?? "unknown")",
            "macOS: \(macOS), \(Self.processor)",
            "Brewski: \(brewski ?? "unknown")",
        ]
    }
}

/// Takes out of a text who someone is and what is secret.
public struct Privacy: Sendable {
    /// For example `/Users/anna`.
    let homeFolder: String
    let userName: String

    public static var current: Privacy { Privacy(homeFolder: NSHomeDirectory(), userName: NSUserName()) }

    /// Names that say nothing about anyone, and that Homebrew's own words are full of.
    private static let commonNames: Set<String> = ["admin", "administrator", "brew", "homebrew", "root", "staff", "user", "users"]

    private static let hidden = "[hidden]"

    /// What is secret, whoever it is about. The first group stays.
    private static let secrets: [(pattern: String, template: String)] = [
        // https://name:password@example.com, or with only one of the two. Up to the last @ before the path.
        (#"([a-z][a-z0-9+.-]*://)[^/\s'"<>]*@"#, "$1"),
        // The same with a / in the password, which doesn't belong there but happens. Not a port.
        (#"([a-z][a-z0-9+.-]*://)[^/\s'"<>:]+:(?!\d+(?:[/\s'"]|$))[^\s'"<>]*@"#, "$1"),
        // The same without the first part, as a proxy can be written.
        (#"()(?<![\w/@.:-])[^\s:/@'"=]+:[^\s/@'"]+@(?=[\w.-]+(?::\d+|\.[a-z]{2,}))"#, ""),
        // In the rest of an address, in a setting or in a header.
        (#"\b((?:proxy-)?authorization:\s*(?:bearer|basic|token|digest)?\s*)[^\s'"][^'"\n]*"#, "$1\(hidden)"),
        (##"\b((?:[\w-]*(?:token|password|passwd|passphrase|secret|signature|credential|api[_-]?key)|auth|sig|key|pwd)=)[^\s&'"#;]+"##, "$1\(hidden)"),
        (#"()\b(?:gh[pousr]_[A-Za-z0-9]{16,}|github_pat_\w{16,}|glpat-[\w-]{16,})"#, hidden),
    ]

    func clean(_ text: String) -> String {
        var text = text
        for (pattern, template) in Self.secrets { text = Self.replace(pattern, in: text, with: template) }
        // A path can be written in more than one way: through a link, or as an address.
        let folders = Set([homeFolder, URL(filePath: homeFolder).resolvingSymlinksInPath().path, "/Users/\(userName)"])
            .filter { $0.count > 1 }
        for folder in folders.sorted(by: { $0.count > $1.count }) {
            let encoded = folder.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? folder
            for way in Set([folder, encoded]) {
                text = Self.replace("()\(NSRegularExpression.escapedPattern(for: way))(?![\\w-])", in: text, with: "~")
            }
        }
        // Also on its own, such as in "sudo chown -R anna /opt/homebrew/Cellar".
        let names = Set([userName, URL(filePath: homeFolder).lastPathComponent])
            .filter { $0.count > 1 && !Self.commonNames.contains($0.lowercased()) }
        for name in names {
            text = Self.replace(
                "()(?<![\\w])\(NSRegularExpression.escapedPattern(for: name))(?![\\w])", in: text, with: "[you]")
        }
        return text
    }

    /// Not Swift's own patterns: those take seconds for a long output.
    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            assertionFailure("A pattern that isn't right: \(pattern)")
            return text
        }
        return expression.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
