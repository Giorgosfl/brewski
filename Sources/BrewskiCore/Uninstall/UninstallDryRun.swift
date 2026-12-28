/// The answer of `brew uninstall --dry-run`.
///
/// As strict as `DryRun`, for the same reason: anything unexpected makes all of it `nil`.
struct UninstallDryRun: Equatable {
    struct Part: Equatable {
        /// Without the source in front.
        let name: String
        /// Only given for command-line tools.
        var version: String?
    }

    /// What was asked for.
    private(set) var requested: [Part] = []
    /// Extras that nothing needs any more afterwards. Also those that nothing needed before.
    private(set) var unused: [String] = []

    /// - Parameter lines: What it wrote to standard output.
    init?(_ lines: [String]) {
        var expected = 0
        var isLookingUp = false
        for line in lines where !line.allSatisfy(\.isWhitespace) {
            if let match = line.wholeMatch(of: /==> Would autoremove (\d+) unneeded formulae?:/), let count = Int(match.1) {
                guard !requested.isEmpty, expected == 0, unused.isEmpty else { return nil }
                expected = count
                isLookingUp = false
            } else if line.hasPrefix("==> Downloading ") || line.hasPrefix("==> Fetching ") {
                // Not part of the answer, and neither are the lines below it.
                guard expected == 0 else { return nil }
                isLookingUp = true
            } else if let match = line.wholeMatch(of: /Would uninstall Cask (\S+)/), expected == 0 {
                requested.append(Part(name: String(match.1)))
                isLookingUp = false
            } else if let match = line.wholeMatch(of: /Would uninstall (\S+) (\S+)/), expected == 0 {
                requested.append(Part(name: String(match.1), version: String(match.2)))
                isLookingUp = false
            } else if expected > 0, line.wholeMatch(of: /[^\s=]\S*/) != nil {
                unused.append(line)
            } else if expected == 0, line.hasPrefix("/"), !requested.isEmpty {
                // A link to one of its files.
            } else if !isLookingUp {
                return nil
            }
        }
        guard !requested.isEmpty, unused.count == expected else { return nil }
    }
}
