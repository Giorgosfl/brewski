import Foundation

/// How a problem is recognised.
///
/// The words are those of Homebrew's source, `curl`, `git`, `sudo` and macOS's `installer`. Homebrew
/// begins an error with `Error: ` and a warning with `Warning: `, and both can go on for several lines.
extension BrewProblem {
    /// For a command that didn't work. A warning isn't taken for the reason as long as there is an error.
    /// - Parameter account: Whoever is logged in.
    public init?(in output: BrewOutput, account: Account = .current) {
        let words = Statements(output.lines)
        guard let problem = Self.first(in: words, from: [.error, .other]) ?? (words.has(.error) ? nil : Self.first(in: words, from: [.warning]))
        else { return nil }
        self = problem == .needsPassword && account == .standard ? .needsAdministrator : problem
    }

    /// For something that went well so far, such as a dry run: what will probably get in the way of the
    /// real thing. Never say that something went wrong because of this.
    init?(ahead output: BrewOutput) {
        guard let problem = Self.first(in: Statements(output.lines), from: [.error, .other, .warning, .passed]) else { return nil }
        self = problem
    }

    private static func first(in words: Statements, from speakers: Set<Statements.Speaker>) -> BrewProblem? {
        for rule in rules {
            // What a build printed can say anything. It only counts for what the Mac itself has too little of.
            let speakers = rule.readsBuilds ? speakers.union([.build]) : speakers
            for line in words.lines(with: rule.clues) where speakers.contains(words.speakers[line]) {
                // Homebrew can try something more than once, or do without.
                if rule.isAboutConnection, words.speakers[line] == .other, !words.isAboutDownload { continue }
                if let problem = rule.problem(words, line) { return problem }
            }
        }
        return nil
    }
}

/// The lines of an output, and what each of them belongs to.
struct Statements {
    enum Speaker {
        /// Homebrew's error, with the lines that go with it.
        case error
        case warning
        /// Something that didn't work but was tried again, or done without.
        case passed
        /// Homebrew's headings. They only say what it is doing.
        case heading
        /// The last lines of a build, which Homebrew shows when that failed.
        case build
        /// Homebrew's own programs, such as `curl`, and everything else.
        case other
    }

    let lines: [String]
    let speakers: [Speaker]
    /// Whether what Homebrew calls the error can come from a download that failed, or it doesn't say.
    private(set) var isAboutDownload = true

    /// All of it, to look for a text without going through it line by line: that takes seconds when a
    /// command printed a lot.
    private let bytes: [UInt8]
    private let starts: [Int]

    init(_ lines: [String]) {
        self.lines = lines
        speakers = Self.speakers(of: lines)
        var bytes: [UInt8] = [], starts: [Int] = []
        starts.reserveCapacity(lines.count)
        for line in lines {
            starts.append(bytes.count)
            bytes.append(contentsOf: line.utf8)
            bytes.append(UInt8(ascii: "\n"))
        }
        self.bytes = bytes
        self.starts = starts
        if has(.error) {
            let clues = ["ownload", "etch", "curl", "`git", " git ", "lone", "esource", "irror", "API"]
            isAboutDownload = self.lines(with: clues).contains { speakers[$0] == .error }
        }
    }

    func has(_ speaker: Speaker) -> Bool { speakers.contains(speaker) }

    /// The numbers of the lines with any of these texts in them, in their order.
    func lines(with texts: [String]) -> [Int] {
        var found: Set<Int> = []
        bytes.withUnsafeBytes { all in
            guard let start = all.baseAddress else { return }
            for text in texts {
                let text = Array(text.utf8)
                var from = 0
                while let match = memmem(start + from, all.count - from, text, text.count) {
                    let line = number(at: start.distance(to: UnsafeRawPointer(match)))
                    found.insert(line)
                    guard line + 1 < starts.count else { break }
                    from = starts[line + 1]
                }
            }
        }
        return found.sorted()
    }

    private func number(at position: Int) -> Int {
        var low = 0, high = starts.count
        while high - low > 1 {
            let middle = (low + high) / 2
            if starts[middle] <= position { low = middle } else { high = middle }
        }
        return low
    }

    /// These say who they are themselves, so they don't belong to the warning above them.
    private static let programs = ["curl: (", "sudo: ", "fatal: ", "error: ", "installer: ", "tar: "]

    private static func speakers(of lines: [String]) -> [Speaker] {
        var speakers: [Speaker] = []
        speakers.reserveCapacity(lines.count)
        var current = Speaker.other
        var buildLines = 0
        for line in lines {
            if buildLines > 0 {
                buildLines -= 1
                speakers.append(.build)
                continue
            }
            if line.hasPrefix("==> ") {
                current = .other
                speakers.append(.heading)
                continue
            }
            if line.hasPrefix("Error: ") {
                current = .error
            } else if line.hasPrefix("Warning: ") {
                current = .warning
                if line.contains("falling back to cached version") || line.contains("Will retry in") {
                    // What it is about comes right before it.
                    speakers.append(.passed)
                    for earlier in speakers.indices.dropLast().reversed() {
                        guard speakers[earlier] == .other, lines[earlier].hasPrefix("curl: (") else { break }
                        speakers[earlier] = .passed
                    }
                    current = .passed
                    continue
                }
            } else if line.hasPrefix("Last "), let count = line.firstMatch(of: /^Last (\d+) lines from .+:$/)?.1 {
                buildLines = Int(count) ?? 0
                current = .other
            } else if current != .error, programs.contains(where: line.hasPrefix) {
                current = .other
            }
            speakers.append(current)
        }
        return speakers
    }
}

extension BrewOutput {
    /// The line that says best what went wrong: Homebrew's first error, or else the last thing that was
    /// said and isn't a warning.
    public var mainError: String? {
        func isEmpty(_ line: String) -> Bool { line.allSatisfy(\.isWhitespace) }
        if let index = lines.firstIndex(where: { $0.hasPrefix("Error: ") }) {
            let error = String(lines[index].dropFirst("Error: ".count))
            // "Here's the output:" says nothing without what comes after it.
            guard error.hasSuffix(":"), let more = lines[(index + 1)...].first(where: { !isEmpty($0) }) else { return error }
            return "\(error) \(more.trimmingCharacters(in: .whitespaces))"
        }
        let speakers = Statements(lines).speakers
        let last = lines.indices.last { !isEmpty(lines[$0]) && speakers[$0] != .warning && speakers[$0] != .passed }
        return last.map { lines[$0] } ?? lines.last { !isEmpty($0) }
    }

    /// `mainError` as a sentence, for when Brewski has no words of its own.
    var quote: String {
        mainError.map { "Homebrew says: “\($0)”." } ?? "It didn't work, and Homebrew didn't say why."
    }
}

// MARK: The rules

private struct Rule: Sendable {
    /// Only lines with one of these are looked at. Exactly as they are printed.
    let clues: [String]
    /// `curl` and `git` say these about anything they try.
    var isAboutConnection = false
    var readsBuilds = false
    /// Gets everything and the number of the line, because some problems are told in several lines.
    let problem: @Sendable (Statements, Int) -> BrewProblem?

    static func says(_ clues: String..., is problem: BrewProblem) -> Rule {
        Rule(clues: clues) { _, _ in problem }
    }

    static func line(_ clues: String..., problem: @escaping @Sendable (String) -> BrewProblem?) -> Rule {
        Rule(clues: clues) { words, line in problem(words.lines[line]) }
    }

    /// - Parameters:
    ///   - codes: Those of `curl`.
    ///   - texts: What it says about the same when `git` uses it, which leaves the code out.
    static func connection(_ codes: Set<Int>, _ texts: [String], is problem: BrewProblem) -> Rule {
        Rule(clues: ["curl: (", "curl exit "] + texts, isAboutConnection: true) { words, line in
            let line = words.lines[line]
            if texts.contains(where: line.contains) { return problem }
            guard let match = line.firstMatch(of: /curl: \((\d+)\)|curl exit (\d+)\)/), let code = (match.1 ?? match.2).flatMap({ Int($0) })
            else { return nil }
            return codes.contains(code) ? problem : nil
        }
    }

    static func status(_ codes: ClosedRange<Int>..., is problem: BrewProblem) -> Rule {
        Rule(clues: ["requested URL returned error: "], isAboutConnection: true) { words, line in
            guard let code = words.lines[line].firstMatch(of: /requested URL returned error: (\d+)/).flatMap({ Int($0.1) }) else { return nil }
            return codes.contains { $0.contains(code) } ? problem : nil
        }
    }
}

extension BrewProblem {
    /// The first rule that fits any line wins, so the most telling ones come first: a cause before what it
    /// led to, and something only one item has before something that is about everything.
    private static let rules: [Rule] = [
        // Whatever else went wrong is because of this. The last four are what the `installer` of macOS says.
        Rule(
            clues: ["No space left on device", "Disc quota exceeded", "Not enough disk space to extract",
                    "There is not enough space available on ", "There is not enough free space on this disk",
                    "ran out of space during the installation", "have enough free space"],
            readsBuilds: true) { _, _ in .diskFull },

        // MARK: The admin password
        .line("incorrect password attempt") { $0.contains(/\d+ incorrect password attempt/) ? .wrongPassword : nil },
        .says(" is not in the sudoers file", " may not run sudo on ", " is not allowed to run sudo on ", is: .needsAdministrator),
        // What `sudo` says when it can't ask or gets no answer, and Homebrew when it may not use `sudo`.
        .says("a terminal is required to read the password", "sudo: a password is required", "sudo: no tty present",
              "sudo: no password was provided", "sudo: no askpass program", "but sudo is unavailable", is: .needsPassword),

        // MARK: What is already there
        .line("It seems there is already a") { line in
            line.firstMatch(of: /It seems there is already an? .+ at '(.+)'/).map { .alreadyThere(path: String($0.1)) }
        },
        .line("from untrusted tap") { .unofficialSource(UnofficialItem(refusal: $0)) },
        .says("This command requires the tap ", is: .unofficialSource(nil)),
        .line("is different from the one being installed") {
            $0.contains(/It seems the existing .+ is different from the one being installed/) ? .differentVersion : nil
        },
        .line("conflicts with '") { line in
            line.firstMatch(of: /Cask '.+' conflicts with '(.+)'\./).map { .conflicts(with: [String($0.1)], .app) }
        },
        Rule(clues: ["because conflicting formulae are installed"]) { words, line in
            // One per line, indented, with the reason after it.
            let names = words.lines[(line + 1)...].prefix { $0.hasPrefix("  ") }
                .compactMap { $0.firstMatch(of: /^  (\S+?)(?::|$)/).map { String($0.1) } }
            return names.isEmpty ? nil : .conflicts(with: names, .commandLineTool)
        },

        // MARK: What this Mac can't do
        .line("does not run on macOS versions ") { line in
            guard let match = line.firstMatch(of: /macOS versions (older|newer|other) than (.+?)\.?$/) else { return nil }
            let version = String(match.2)
            return .needsMacOS(match.1 == "older" ? .orNewer(version) : match.1 == "newer" ? .orOlder(version) : .only(version))
        },
        .line("due to an upstream incompatibility") { line in
            line.firstMatch(of: /versions newer than (.+) due to an upstream incompatibility/).map { .needsMacOS(.orOlder(String($0.1))) }
        },
        // The `installer` of macOS.
        .line("or later is required") { line in
            line.firstMatch(of: /because macOS version (.+) or later is required/).map { .needsMacOS(.orNewer(String($0.1))) }
        },
        .says("requires a newer system version", is: .needsMacOS(.orNewer(nil))),
        .says("is incompatible with this version of macOS", "is not compatible with this version of macOS",
              "because the version of macOS is too new", is: .needsMacOS(.another)),
        .line("depends on hardware architecture being one of [", " architecture is required for this software") { line in
            let wanted = line.firstMatch(of: /being one of \[(.*?)\], but/)?.1
                ?? line.firstMatch(of: /The (\S+) architecture is required/)?.1 ?? ""
            let isApple = wanted.contains("arm"), isIntel = wanted.contains("intel") || wanted.contains("x86_64")
            return .needsProcessor(isApple == isIntel ? nil : isApple ? .appleSilicon : .intel)
        },
        .says("This cask requires Linux", "Linux is required for this software", "This cask is not available on macOS", is: .notForMac),
        .says("forbidden for installation by ", is: .forbidden),
        .says("You have not agreed to the Xcode license", is: .needsXcodeLicence),
        .says("A full installation of Xcode.app", is: .needsXcode),
        .line("below the minimum supported version", " does not support macOS ") {
            $0.contains(/Your (Command Line Tools|Xcode).* (does not support macOS|are below the minimum)|Xcode .+ is below the minimum/)
                ? .oldDeveloperTools : nil
        },
        .says("No developer tools installed", "No macOS SDK found", "invalid active developer path",
              "cannot be installed from bottle and must be", "cannot be installed from bottles and must be", is: .needsDeveloperTools),

        // MARK: Downloading
        .connection([51, 60, 77, 83], ["SSL certificate problem", "server certificate verification failed"], is: .connectionNotTrusted),
        .connection(
            [5, 97],
            ["Could not resolve proxy", "HTTP code 407 from proxy", "CONNECT tunnel failed", "requested URL returned error: 407"], is: .proxy),
        Rule(clues: ["Rate limit exceeded for "]) { words, line in
            let wait = words.lines[line...].prefix(3).lazy
                .compactMap { $0.firstMatch(of: /Try again in ([0-9a-z ]+)/)?.1 }.first
            return .gitHubLimit(wait: wait.map { $0.trimmingCharacters(in: .whitespaces) })
        },
        .says("API rate limit exceeded", is: .gitHubLimit(wait: nil)),
        .says("Your GitHub CLI login session may be invalid", "The GitHub credentials in the macOS keychain may be invalid",
              "`$HOMEBREW_GITHUB_API_TOKEN` may be invalid", is: .gitHubLogin),
        .status(429...429, is: .tooManyRequests),
        .status(404...404, 410...410, is: .downloadGone),
        .status(401...403, 451...451, is: .downloadRefused),
        .status(500...599, is: .serverTrouble),
        // Name not found, no connection, timed out, no secure connection.
        .connection(
            [6, 7, 28, 35], ["': Could not resolve host", "': Failed to connect", "': Operation timed out"], is: .noConnection),
        .connection(
            [16, 18, 52, 55, 56, 92],
            ["Connection reset by peer", "the remote end hung up unexpectedly", "RPC failed; curl"], is: .connectionDropped),
        // Comes after the two below, but says more.
        .says("The start of the downloaded file is HTML/XML, not a binary", is: .webPageInstead),
        .says("reports different checksum", "SHA-256 mismatch", "SHA256 mismatch", "Checksum mismatch.", is: .downloadChanged),
        .connection([23], ["Could not write download to "], is: .downloadNotSaved),
        .says("Homebrew could not read valid JSON from ", "Failed to verify the data (", is: .listUnusable),
        .line(" definition is invalid", " is unreadable") {
            $0.contains(/Cask '.+' (definition is invalid|is unreadable)/) ? .listUnusable : nil
        },

        // MARK: Homebrew
        // Before what can't be found or changed, because that can be the consequence.
        .line("process has already locked ", "process is already running") {
            $0.contains(/process has already locked |Another `brew .+` process is already running/) ? .homebrewBusy : nil
        },
        .line(" is not writable.") { line in
            // `brew link` says it about any folder in its way, `brew update` about its own.
            line.firstMatch(of: /^(?:Error: )?(\/.+) is not writable\./).map { .folderNotWritable(path: String($0.1)) }
        },
        .line("Cannot create a lock for ") { line in
            line.firstMatch(of: /\ in (\/.+?)[.!]?$/).map { .folderNotWritable(path: String($0.1)) }
        },
        Rule(clues: ["The following directories are not writable by your user:"]) { words, line in
            words.lines[(line + 1)...].first { $0.hasPrefix("/") }.map { .folderNotWritable(path: $0) }
        },
        Rule(clues: ["Homebrew could not link "]) { words, _ in
            // The rest is on standard output, so it can be anywhere.
            let target = words.lines(with: ["Target /"]).first
            let path = target.map { String(words.lines[$0].dropFirst("Target ".count)) }
            let owner = words.lines(with: ["is a symlink belonging to "]).first.flatMap {
                words.lines[$0].firstMatch(of: /is a symlink belonging to (.+)\. You can unlink it/).map { String($0.1) }
            }
            return .notLinked(path: path, owner: owner)
        },
        .says("Empty installation", is: .unfinished),
        .says("No available formula with the name", "No available formula or cask with the name", "No Cask with this name exists",
              is: .notFound),
        .line(" has been disabled") { $0.contains(/\ has been disabled(?: because|!)/) ? .noLongerOffered : nil },
        .line("which is currently installed", "which are currently installed") { line in
            line.firstMatch(of: /because (?:it is|they are) required (?:by|to build) (.+), which (?:is|are) currently installed/)
                .map { .neededBy(names(in: $0.1)) }
        },
        .line("requires the latest version of pinned") { line in
            line.firstMatch(of: /You must `brew unpin (.+)` as installing .+ requires the latest version of pinned/)
                .map { .needsHeld($0.1.split(separator: " ").map(String.init)) }
        },
        .line("is pinned. You must unpin it", " pinned package") {
            $0.contains(/is pinned\. You must unpin it|Not upgrading \d+ pinned package/) ? .held : nil
        },
        .says("because they require manual installation", is: .manualInstaller),
        .line("' is not there") { line in
            line.firstMatch(of: /It seems the .+ source '(.+)' is not there/).map { .appMissing(path: String($0.1)) }
        },
        .line("No such keg: ", "' is not installed") { $0.contains(/No such keg: |Cask '.+' is not installed/) ? .notInstalled : nil },
        .says("does not have App Management permissions", is: .needsAppManagement),
        .says("Please enable Full Disk Access", is: .needsDiskAccess),
        .says("Could not remove these old kegs", "Permission denied @ ", "Operation not permitted @ ", is: .notAllowed),
        .says(": no bottle available!", is: .noReadyMade),
        .says("installer: The install failed", "installer: The upgrade failed",
              "The Installer encountered an error that caused the installation to fail", is: .installerFailed),
        .line("Last ") { $0.contains(/^Last \d+ lines from .+:$/) ? .buildFailed : nil },

        // Says the least, so it only counts if nothing else does.
        Rule(
            clues: ["Download failed", "download failed for ", "Failed to download ", "Homebrew could not download ", "curl: ("],
            isAboutConnection: true) { _, _ in .downloadFailed },
    ]

    /// Homebrew writes `a`, `a and b` or `a, b and c`.
    private static func names(in list: Substring) -> [String] {
        list.replacing(" and ", with: ", ").split(separator: ", ").map(String.init)
    }
}
