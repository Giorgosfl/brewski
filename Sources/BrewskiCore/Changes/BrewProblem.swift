import Foundation

/// A problem Brewski knows by what Homebrew printed about it, for any kind of command.
///
/// To add one: a case, a rule in `rules`, and its words. What isn't recognised is never hidden:
/// `init` gives `nil` and Homebrew's own error is shown.
public enum BrewProblem: Hashable, Sendable {
    /// Something had to run as administrator, and nobody could be asked for the password.
    case needsPassword
    /// The same, but whoever is logged in isn't an administrator, so no password would do.
    case needsAdministrator
    /// Too many wrong passwords.
    case wrongPassword
    /// Something Homebrew didn't put there is in the way, for example `/Applications/Keka.app`.
    case alreadyThere(path: String)
    /// The source isn't approved on this Mac, or not even known. The item is what has to be approved, if
    /// Homebrew said that in a way that leaves no doubt.
    case unofficialSource(UnofficialItem?)
    /// The app that is there isn't the version Homebrew would install, so it doesn't take it over.
    case differentVersion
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
    /// It needs a newer version of these, but they are held.
    case needsHeld([String])
    /// Its installer has to be opened by hand.
    case manualInstaller
    /// The app isn't where Homebrew put it.
    case appMissing(path: String)
    /// Another `brew` is at it, for example in a terminal.
    case homebrewBusy
    case notInstalled
    /// macOS keeps other apps out of `/Applications`.
    case needsAppManagement
    /// macOS keeps apps out of some folders with other apps' data.
    case needsDiskAccess
    /// Files that belong to someone else, or that are protected.
    case notAllowed

    /// - Parameter account: Whoever is logged in.
    public init?(in output: BrewOutput, account: Account = .current) {
        for rule in Self.rules {
            for line in output.lines {
                if let problem = rule(line) {
                    self = problem == .needsPassword && account == .standard ? .needsAdministrator : problem
                    return
                }
            }
        }
        return nil
    }

    /// The first rule that fits any line wins, so the most telling ones come first.
    private static let rules: [@Sendable (String) -> BrewProblem?] = [
        { line in line.contains(/\d+ incorrect password attempt/) ? .wrongPassword : nil },
        contains([" is not in the sudoers file", " may not run sudo on ", " is not allowed to run sudo on "], .needsAdministrator),
        // What `sudo` says when it can't ask or gets no answer, and Homebrew when it may not use `sudo`.
        contains(
            ["a terminal is required to read the password", "sudo: a password is required", "sudo: no tty present",
             "sudo: no password was provided", "sudo: no askpass program", "but sudo is unavailable"],
            .needsPassword
        ),
        { line in
            line.firstMatch(of: /It seems there is already an? .+ at '(.+)'/).map { .alreadyThere(path: String($0.1)) }
        },
        { line in line.contains("from untrusted tap") ? .unofficialSource(UnofficialItem(refusal: line)) : nil },
        contains(["This command requires the tap "], .unofficialSource(nil)),
        { line in line.contains(/It seems the existing .+ is different from the one being installed/) ? .differentVersion : nil },
        contains(["reports different checksum", "SHA-256 mismatch", "SHA256 mismatch"], .downloadChanged),
        { line in
            // Name not found, no connection, timed out. The second is what `git` says.
            line.contains(/curl: \((6|7|28)\)|unable to access '.+': (Could not resolve|Failed to connect)/) ? .noConnection : nil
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
        { line in
            line.firstMatch(of: /You must `brew unpin (.+)` as installing .+ requires the latest version of pinned/)
                .map { .needsHeld($0.1.split(separator: " ").map(String.init)) }
        },
        { line in line.contains(/is pinned\. You must unpin it|Not upgrading \d+ pinned package/) ? .held : nil },
        contains(["because they require manual installation"], .manualInstaller),
        { line in
            line.firstMatch(of: /It seems the .+ source '(.+)' is not there/).map { .appMissing(path: String($0.1)) }
        },
        { line in line.contains(/process has already locked |Another `brew .+` process is already running/) ? .homebrewBusy : nil },
        { line in line.contains(/No such keg: |Cask '.+' is not installed/) ? .notInstalled : nil },
        contains(["does not have App Management permissions"], .needsAppManagement),
        contains(["Please enable Full Disk Access"], .needsDiskAccess),
        contains(["Could not remove these old kegs", "Permission denied @ ", "Operation not permitted @ "], .notAllowed),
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
            "This needs the admin password, but Brewski couldn't ask for it."
        case .needsAdministrator:
            "Only an administrator of this Mac can do this, and your account isn't one. Someone else's password can't be used here."
        case .wrongPassword:
            "The password wasn't right, and macOS gives up after a few tries."
        case .alreadyThere(let path):
            "There is already something at \(path) that Homebrew didn't put there, and Brewski won't replace it."
        case .unofficialSource:
            "This comes from an unofficial source that isn't approved on this Mac."
        case .differentVersion:
            "The app that is already there has another version than the one Homebrew would install, so Homebrew didn't take it over."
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
        case .needsHeld(let names):
            "It needs a newer version of \(names.asList), but \(names.count == 1 ? "that is" : "those are") held."
        case .manualInstaller:
            "It has an installer that has to be opened by hand, so Homebrew can't do this."
        case .appMissing(let path):
            "Homebrew expected something at \(path), but it isn't there."
        case .homebrewBusy:
            "Another Homebrew command is running on this Mac, for example in Terminal."
        case .notInstalled:
            "Homebrew says it isn't installed."
        case .needsAppManagement:
            "macOS doesn't let Brewski change or remove apps yet."
        case .needsDiskAccess:
            "macOS doesn't let Brewski remove some of the files."
        case .notAllowed:
            "Homebrew isn't allowed to change some of the files. They may belong to another account on this Mac."
        }
    }

    /// What someone can do about it, if there is anything.
    public var advice: String? {
        switch self {
        case .noConnection: "Check your internet connection, then try again."
        case .downloadChanged, .downloadFailed: "Try again later. If it keeps happening, the problem is with the download itself."
        case .held: "Stop holding it first. The button for that is on its details page."
        case .needsHeld(let names):
            "Stop holding \(names.asList) first. The button for that is on the details page."
        case .appMissing: "If it was moved, put it back. If it was deleted, uninstall it here and install it again."
        case .homebrewBusy: "Wait until that is done, then try again."
        case .needsAppManagement:
            Self.permissionAdvice(.appManagement)
        case .needsDiskAccess:
            Self.permissionAdvice(.fullDiskAccess)
        case .needsPassword: "Quit Brewski and open it again, then try once more."
        case .needsAdministrator:
            "An administrator can make your account one too, in System Settings, under Users & Groups. "
                + "Or do this while an administrator is logged in."
        case .wrongPassword: "Try again with the password you log in to this Mac with."
        case .alreadyThere(let path):
            // For an app it depends on what was being done. See `JobReport.init(installing:)`.
            path.hasSuffix(".app") ? nil : "Move it somewhere else if you still need it, then try again."
        case .differentVersion:
            "Update the app itself first and try again. Or move it to the Trash and install it here. Its settings stay."
        case .unofficialSource(let item):
            item == nil ? nil : "Look at the source first, and decide whether you trust it."
        case .notFound, .neededBy, .notInstalled, .manualInstaller,
             .notAllowed: nil
        }
    }

    /// Something Brewski can do about it, for on a button.
    public var remedy: Remedy? {
        switch self {
        case .needsAppManagement: .openSettings(.appManagement)
        case .needsDiskAccess: .openSettings(.fullDiskAccess)
        case .unofficialSource(let item?): .lookAtSource(item)
        default: nil
        }
    }

    /// macOS counts Homebrew as a part of Brewski here, because Brewski started it.
    private static func permissionAdvice(_ page: SettingsPage) -> String {
        "Turn on Brewski in System Settings, under Privacy & Security, \(page.title). Then try again. "
            + "If it still doesn't work, quit Brewski and open it again."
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
