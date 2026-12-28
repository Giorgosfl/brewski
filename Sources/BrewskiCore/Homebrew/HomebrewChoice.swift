import Foundation

/// Finds `brew` in what someone chose, before anything is run.
enum HomebrewChoice {
    /// - Parameters:
    ///   - chosen: The folder Homebrew is in, its `bin`, or `brew` itself.
    ///   - usual: Where Homebrew normally is.
    static func program(
        in chosen: URL, usual: [URL] = BrewLocator.standardLocations
    ) throws(HomebrewRefusal) -> URL {
        var isDirectory: ObjCBool = false
        guard chosen.isFileURL, FileManager.default.fileExists(atPath: chosen.path, isDirectory: &isDirectory) else {
            throw .nothingThere(chosen)
        }
        let candidates = isDirectory.boolValue
            ? [chosen.appending(path: "bin/brew"), chosen.appending(path: "brew")] : [chosen]
        guard let program = candidates.first(where: BrewLocator.isProgram) else {
            throw isDirectory.boolValue ? .nothingThere(chosen) : .notAProgram(chosen)
        }
        guard program.lastPathComponent == "brew" else { throw .otherName(program) }

        // On Intel `brew` in the usual place is a link to the one in Homebrew's own folder. What is
        // installed is beside the link, so that is the one to use.
        let real = program.resolvingSymlinksInPath()
        return usual.first { BrewLocator.isProgram($0) && $0.resolvingSymlinksInPath() == real }
            ?? program.standardizedFileURL
    }
}

/// Why Brewski doesn't use what someone chose.
public enum HomebrewRefusal: Error, Hashable, Sendable {
    /// No `brew` in that folder.
    case nothingThere(URL)
    case notAProgram(URL)
    /// Homebrew's program is always called `brew`.
    case otherName(URL)
    /// It was started to ask for its version, and that went wrong or gave another answer than Homebrew does.
    case notHomebrew(URL, BrewTrouble)
    /// Something is going on with the Homebrew that is used now.
    case busy

    public var explanation: String {
        switch self {
        case .nothingThere(let url):
            "There is no Homebrew in \(url.path). Choose the folder that has “bin” in it, and “brew” in that."
        case .notAProgram(let url):
            "\(url.path) isn't a program that can be run, so it can't be Homebrew."
        case .otherName(let url):
            "Homebrew's program is always called “brew”, and this is “\(url.lastPathComponent)”. Brewski didn't run it."
        case .notHomebrew(let url, .noAnswer):
            "Brewski asked \(url.path) for its version and got no answer, so it isn't used."
        case .notHomebrew(let url, .couldNotStart(let message)):
            "\(url.path) couldn't be started, so it isn't used: \(message)."
        case .notHomebrew(let url, .error):
            "Brewski asked \(url.path) for its version and got an error, so it isn't used."
        case .notHomebrew(let url, _):
            "\(url.path) didn't answer the way Homebrew does, so it isn't used."
        case .busy:
            "Brewski is still working with the Homebrew it uses now. Try again when that is done."
        }
    }
}
