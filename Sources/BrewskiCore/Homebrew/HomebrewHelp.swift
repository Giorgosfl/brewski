import Foundation

/// What to say when there is no Homebrew that can be used, and what someone can do about it. Only words:
/// how it looks is up to the view.
public struct HomebrewHelp: Hashable, Sendable {
    public struct Step: Hashable, Sendable {
        public let title: String
        public let text: String
        public let action: Action?

        init(_ title: String, _ text: String, _ action: Action? = nil) {
            self.title = title
            self.text = text
            self.action = action
        }
    }

    public enum Action: Hashable, Sendable {
        /// Opens `HomebrewHelp.website`. Brewski never gets or runs the installer itself.
        case openWebsite
        /// To run in Terminal. Brewski only shows it and copies it.
        case command(String)
        case checkAgain
        /// `Doctor.check()`
        case checkItself
    }

    public static let website = URL(string: "https://brew.sh")!

    /// Short enough for a sidebar.
    public let label: String
    public let title: String
    public let message: String
    /// In the order in which to try them.
    public let steps: [Step]
    /// Where it was looked for, or what was found and where.
    public let found: String
    /// What Homebrew itself said, if that is worth reading.
    public let words: BrewWords?

    /// `nil` when all is well, and while nobody knows yet.
    @MainActor public init?(_ homebrew: HomebrewModel) {
        self.init(homebrew.status, chosen: homebrew.chosen)
    }

    init?(_ status: BrewStatus?, chosen: URL?) {
        switch status {
        case nil, .found:
            return nil
        case .missing where chosen != nil:
            self.init(goneFrom: chosen!)
        case .missing(let checked):
            self.init(missingFrom: checked)
        case .notWorking(let executable, let trouble):
            self.init(trouble, at: executable)
        }
    }

    private init(
        label: String, title: String, message: String, steps: [Step], found: String, words: String? = nil
    ) {
        self.label = label
        self.title = title
        self.message = message
        self.steps = steps
        self.found = found
        self.words = words.flatMap(BrewWords.init)
    }

    private init(missingFrom checked: [URL]) {
        self.init(
            label: "Homebrew not found",
            title: "Brewski needs Homebrew",
            message: "Brewski is a window onto Homebrew, the free tool that installs and updates apps and command-line "
                + "tools on a Mac. Brewski didn't find it on this Mac. You can look around in Browse without it, "
                + "but not install anything.",
            steps: [
                Step(
                    "Get Homebrew from its own site",
                    "brew.sh shows one line to copy. Paste it in Terminal, an app that is on every Mac, and press Return. "
                        + "It first says what it is going to do. It asks once for the password you log in to this Mac "
                        + "with, and you don't see anything while you type that. It can take a few minutes.",
                    .openWebsite),
                Step(
                    "Come back here",
                    "No need to restart Brewski. It looks again when you come back to it, and when you say so.",
                    .checkAgain),
            ],
            found: "Brewski looked in \(checked.map(\.homebrewFolder).formatted(.list(type: .and)))."
        )
    }

    private init(goneFrom chosen: URL) {
        self.init(
            label: "Homebrew not found",
            title: "Homebrew isn't where you chose it",
            message: "You told Brewski where Homebrew is, and it isn't there any more. What you installed with it may still be there.",
            steps: [
                Step(
                    "Is it on another disk?",
                    "Connect that disk, and come back here. Brewski looks again when you do, and when you say so.",
                    .checkAgain),
                Step(
                    "Did you move or remove it?",
                    "Choose where it is now, or let Brewski look in the usual places. Both are below."),
            ],
            found: "Brewski looked for \(chosen.path)."
        )
    }

    private init(_ trouble: BrewTrouble, at executable: URL) {
        let place = "Found at \(executable.path)."
        let command = BrewLocator.standardLocations.contains(executable) ? "brew" : executable.path.quotedForTerminal
        switch trouble {
        case .tooOld(let installation):
            self.init(
                label: "Homebrew is too old",
                title: "Homebrew is too old for Brewski",
                message: "This Mac has Homebrew \(installation.shortVersion ?? installation.version), and Brewski needs "
                    + "\(BrewInstallation.oldestUsable) or newer. Older ones can't say beforehand what uninstalling something removes.",
                steps: [
                    Step(
                        "Update Homebrew",
                        "Run this in Terminal. It gets the newest Homebrew, and updates none of your apps.",
                        .command("\(command) update")),
                    Step("Come back here", "Brewski looks again when you do, and when you say so.", .checkAgain),
                ],
                found: "Version \(installation.version), found at \(executable.path)."
            )
        case .noAnswer:
            self.init(
                label: "Homebrew doesn't answer",
                title: "Homebrew is here, but it doesn't answer",
                message: "Brewski asked for its version, which normally takes less than a second, and heard nothing. "
                    + "What you installed is still there.",
                steps: [
                    Step(
                        "Wait a moment and check again",
                        "This Mac may be very busy, or macOS may be asking something in another window.",
                        .checkAgain),
                    Self.checkItself,
                    Self.repair,
                ],
                found: place
            )
        case .error(let said):
            let cause = Self.cause(said)
            self.init(
                label: "Homebrew isn't working",
                title: "Homebrew is here, but it isn't working",
                message: (cause?.message ?? "Brewski asked for its version and got an error.")
                    + " What you installed is still there.",
                steps: (cause?.step).map { [$0, Self.again, Self.checkItself] } ?? [Self.checkItself, Self.repair, Self.again],
                found: place,
                words: said
            )
        case .couldNotStart(let message):
            self.init(
                label: "Homebrew isn't working",
                title: "Homebrew is here, but macOS can't start it",
                message: "What you installed is still there. macOS says: \(message).",
                steps: [Self.repair, Self.again],
                found: place
            )
        case .notHomebrew(let said):
            self.init(
                label: "Homebrew isn't working",
                title: "This doesn't look like Homebrew",
                message: "There is a program called “brew” in Homebrew's place, but it doesn't answer the way Homebrew does. "
                    + "Brewski doesn't use it for anything else.",
                steps: [Self.repair, Self.again],
                found: place,
                words: said
            )
        }
    }

    private static let checkItself = Step(
        "Let Homebrew check itself", "It looks for problems and changes nothing.", .checkItself)

    /// The installer gets Homebrew's own files again, and doesn't touch what was installed with it.
    private static let repair = Step(
        "Install Homebrew again",
        "If nothing else helps, follow the steps on brew.sh. That puts Homebrew's own files back, and leaves what you "
            + "installed alone.",
        .openWebsite)

    private static let again = Step(
        "Come back here", "Brewski looks again when you do, and when you say so.", .checkAgain)

    /// The errors that people really meet here.
    private static func cause(_ said: String) -> (message: String, step: Step)? {
        if said.contains("invalid active developer path") || said.contains("no developer tools were found") {
            return (
                "It needs Apple's Command Line Tools, and those are missing. That happens after a big macOS update.",
                Step(
                    "Install Apple's Command Line Tools",
                    "Run this in Terminal. macOS then asks whether to install them.", .command("xcode-select --install"))
            )
        }
        if said.contains("Permission denied") || said.contains("Operation not permitted") {
            return (
                "Your account isn't allowed to read all of it. It may belong to another account on this Mac.",
                Step(
                    "Ask whoever installed it",
                    "Someone who is an administrator of this Mac can give your account access to Homebrew's folder.")
            )
        }
        return nil
    }
}

/// Something Homebrew said, word for word.
public struct BrewWords: Hashable, Sendable {
    public let lines: [String]

    /// `nil` if there is nothing to read.
    init?(_ text: String) {
        self.init(text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
    }

    init?(_ lines: [String]) {
        let lines = lines.trimmed
        if lines.isEmpty { return nil }
        self.lines = lines
    }

    public var text: String { lines.joined(separator: "\n") }
    public var output: BrewOutput { BrewOutput(lines: lines) }
}

/// What to say where someone chooses which Homebrew to use.
public enum HomebrewPlaceWording {
    /// Has to be visible before anything is chosen.
    public static let warning =
        "Brewski runs the Homebrew you choose, now and from then on. Only choose one that you or someone you trust installed."
    public static let instruction = "Choose the folder Homebrew is in. That is the one with “bin” and “Cellar” in it."

    @MainActor public static func title(_ homebrew: HomebrewModel) -> String {
        homebrew.runner == nil ? "Is your Homebrew somewhere else?" : "Which Homebrew Brewski uses"
    }

    @MainActor public static func current(_ homebrew: HomebrewModel) -> String {
        let place = homebrew.chosen ?? homebrew.status?.executable
        guard let place else { return "Brewski looks in the usual places, and didn't find it there." }
        return homebrew.chosen == nil ? "Found by itself: \(place.path)" : "Chosen by you: \(place.path)"
    }
}

extension URL {
    /// `/opt/homebrew` for `/opt/homebrew/bin/brew`, which says more to people.
    fileprivate var homebrewFolder: String {
        let folder = deletingLastPathComponent()
        return folder.lastPathComponent == "bin" ? folder.deletingLastPathComponent().path : folder.path
    }
}

extension String {
    /// So a folder with a space in its name stays one word in Terminal.
    var quotedForTerminal: String {
        wholeMatch(of: /[A-Za-z0-9\/._+@-]+/) != nil ? self : "'" + replacing("'", with: "'\\''") + "'"
    }
}
