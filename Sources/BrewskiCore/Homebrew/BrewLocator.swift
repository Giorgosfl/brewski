import Foundation

/// What Brewski knows about Homebrew on this Mac.
public enum BrewStatus: Hashable, Sendable {
    case found(BrewInstallation)
    /// No `brew` in any of the places checked.
    case missing(checked: [URL])
    /// `brew` is there, but Brewski can't use it.
    case notWorking(executable: URL, BrewTrouble)

    /// Where `brew` is, also if it doesn't work.
    public var executable: URL? {
        switch self {
        case .found(let installation): installation.executable
        case .missing: nil
        case .notWorking(let executable, _): executable
        }
    }

    /// `nil` also when it didn't say.
    public var installation: BrewInstallation? {
        switch self {
        case .found(let installation), .notWorking(_, .tooOld(let installation)): installation
        case .missing, .notWorking: nil
        }
    }

    var isFound: Bool {
        if case .found = self { true } else { false }
    }
}

/// Why a `brew` that is there can't be used.
public enum BrewTrouble: Hashable, Sendable {
    /// It was asked for its version, and said nothing for a long time.
    case noAnswer
    /// macOS couldn't start it. The message is the system's reason.
    case couldNotStart(message: String)
    /// It ended with an error. This is everything it said.
    case error(said: String)
    /// It answered, but not as Homebrew does. So it may be something else that has the same name.
    case notHomebrew(said: String)
    /// It works, but can't do everything Brewski needs. See `BrewInstallation.oldestUsable`.
    case tooOld(BrewInstallation)
}

public struct BrewInstallation: Hashable, Sendable {
    /// The first version with `brew uninstall --dry-run`. Without that nobody can say beforehand what goes.
    public static let oldestUsable = "7.0.13"

    public let executable: URL
    /// As Homebrew reports it, for example `7.0.22-207-gb74f232`. Without its Git history it doesn't
    /// know, and says `>=4.3.0`.
    public let version: String

    public init(executable: URL, version: String) {
        self.executable = executable
        self.version = version
    }

    /// Without the development suffix, for example `7.0.22`. `nil` if Homebrew itself doesn't know.
    public var shortVersion: String? {
        version.first?.isNumber == true ? version.split(separator: "-").first.map(String.init) : nil
    }

    /// Only if that is certain.
    var isTooOld: Bool {
        guard let mine = shortVersion.flatMap({ ReleaseNumber($0) }), let oldest = ReleaseNumber(Self.oldestUsable)
        else { return false }
        return mine < oldest
    }
}

/// Finds Homebrew. Mac apps don't get the terminal's PATH, so it checks the known places.
public struct BrewLocator: Sendable {
    public static let standardLocations = [
        URL(filePath: "/opt/homebrew/bin/brew"),  // Apple Silicon
        URL(filePath: "/usr/local/bin/brew"),  // Intel
    ]

    let locations: [URL]
    /// How long `brew --version` may take. Normally that is less than a second.
    private let patience: Duration

    public init(locations: [URL] = BrewLocator.standardLocations) {
        self.init(locations: locations, patience: .seconds(30))
    }

    init(locations: [URL], patience: Duration) {
        self.locations = locations
        self.patience = patience
    }

    /// The same, but only looking in one place.
    func only(_ location: URL) -> BrewLocator { BrewLocator(locations: [location], patience: patience) }

    /// The first location that holds a program that can be run.
    public func locate() -> URL? { locations.first(where: Self.isProgram) }

    static func isProgram(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && !isDirectory.boolValue
            && FileManager.default.isExecutableFile(atPath: url.path)
    }

    /// Finds Homebrew and asks for its version, away from the caller's thread.
    @concurrent public func status() async -> BrewStatus {
        guard let executable = locate() else { return .missing(checked: locations) }

        // Nothing is lost by stopping this one, so it doesn't get much time for that.
        let run = BrewRunner(executable: executable, politeWait: .seconds(1), firmWait: .seconds(1))
            .start(BrewCommand(["--version"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"]))
        let alarm = Task { [patience] in
            // Time asleep doesn't count.
            try await Task.sleep(for: patience, clock: .suspending)
            run.cancel()
        }
        let result = await run.result()
        alarm.cancel()

        let said = result.output.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch result.outcome {
        case .cancelled: return .notWorking(executable: executable, .noAnswer)
        case .couldNotStart(let message): return .notWorking(executable: executable, .couldNotStart(message: message))
        case .failed: return .notWorking(executable: executable, .error(said: said))
        case .succeeded: break
        }
        guard let version = Self.version(in: said) else {
            return .notWorking(executable: executable, .notHomebrew(said: said))
        }
        let installation = BrewInstallation(executable: executable, version: version)
        return installation.isTooOld ? .notWorking(executable: executable, .tooOld(installation)) : .found(installation)
    }

    /// Reads `7.0.22` from a line saying `Homebrew 7.0.22`.
    static func version(in output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline) {
            let words = line.split(separator: " ")
            guard words.count >= 2, words[0] == "Homebrew" else { continue }
            if words[1].wholeMatch(of: /(>=)?\d.*/) != nil { return String(words[1]) }
        }
        return nil
    }
}
