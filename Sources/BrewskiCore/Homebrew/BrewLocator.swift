import Foundation

/// What Brewski knows about Homebrew on this Mac.
public enum BrewStatus: Hashable, Sendable {
    case found(BrewInstallation)
    /// No `brew` in any of the places checked.
    case missing(checked: [URL])
    /// `brew` is there, but asking for its version didn't work.
    case notWorking(executable: URL, message: String)
}

public struct BrewInstallation: Hashable, Sendable {
    public let executable: URL
    /// As Homebrew reports it, for example `7.0.22-207-gb74f232`.
    public let version: String

    public init(executable: URL, version: String) {
        self.executable = executable
        self.version = version
    }

    /// Without the development suffix, for example `7.0.22`.
    public var shortVersion: String {
        version.split(separator: "-").first.map(String.init) ?? version
    }
}

/// Finds Homebrew. Mac apps don't get the terminal's PATH, so it checks the known places.
public struct BrewLocator: Sendable {
    public static let standardLocations = [
        URL(filePath: "/opt/homebrew/bin/brew"),  // Apple Silicon
        URL(filePath: "/usr/local/bin/brew"),  // Intel
    ]

    private let locations: [URL]

    public init(locations: [URL] = BrewLocator.standardLocations) {
        self.locations = locations
    }

    /// The first location that holds a program that can be run.
    public func locate() -> URL? {
        locations.first { url in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
                && !isDirectory.boolValue
                && FileManager.default.isExecutableFile(atPath: url.path)
        }
    }

    /// Finds Homebrew and asks for its version, away from the caller's thread.
    public func status() async -> BrewStatus {
        await withCheckedContinuation { continuation in
            // Waiting for a process blocks, so keep it off Swift's shared concurrency threads.
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: readStatus())
            }
        }
    }

    private func readStatus() -> BrewStatus {
        guard let executable = locate() else { return .missing(checked: locations) }

        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = ["--version"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return .notWorking(executable: executable, message: error.localizedDescription)
        }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()

        guard process.terminationStatus == 0, let version = Self.version(in: output) else {
            return .notWorking(
                executable: executable,
                message: output.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return .found(BrewInstallation(executable: executable, version: version))
    }

    /// Reads `7.0.22` from a line saying `Homebrew 7.0.22`.
    static func version(in output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline) {
            let words = line.split(separator: " ")
            if words.count >= 2, words[0] == "Homebrew", words[1].first?.isNumber == true {
                return String(words[1])
            }
        }
        return nil
    }
}
