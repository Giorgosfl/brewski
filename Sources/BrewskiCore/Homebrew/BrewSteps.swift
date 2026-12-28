/// The step an install or update is at, going only by what Homebrew really printed.
///
/// Homebrew never says how far along something is, but its headings do say what it is doing. Never goes
/// back: with extras it installs several things in a row, and that all counts as installing.
public struct BrewSteps: Hashable, Sendable {
    public static let titles = ["Download", "Install", "Finish up"]

    /// Counted from 0. `nil` as long as nothing Homebrew printed says so.
    public private(set) var position: Int?

    private let name: String
    /// How many lines were looked at, including those that were let go since.
    private var readCount = 0

    /// `nil` for commands that don't have these steps.
    init?(_ command: BrewCommand, for item: CatalogItem.ID?) {
        guard let item, let verb = command.arguments.first, ["install", "upgrade"].contains(verb) else { return nil }
        name = item.token.split(separator: "/").last.map(String.init) ?? item.token
    }

    /// Only looks at what is new.
    mutating func read(_ output: BrewOutput) {
        let new = output.lines.dropFirst(max(0, readCount - output.omittedLineCount))
        readCount = output.omittedLineCount + output.lines.count
        for line in new {
            if let step = step(in: line), step > (position ?? -1) { position = step }
        }
    }

    private func step(in line: String) -> Int? {
        if line.contains("/Cellar/\(name)/"), line.hasPrefix("🍺") { return 2 }
        // For an app. Homebrew can have another sign in front of it, or none.
        if line.contains("\(name) was successfully ") { return 2 }
        guard line.hasPrefix("==> ") else { return nil }
        let heading = line.dropFirst(4)
        if heading.hasPrefix("Running `brew cleanup \(name)`") { return 2 }
        if heading.hasPrefix("Fetching ") || heading.hasPrefix("Downloading ") { return 0 }
        // "Upgrading 1 outdated package" is only an announcement.
        if heading.contains(/^Upgrading [0-9]+\s/) { return nil }
        let isInstalling = ["Installing ", "Upgrading ", "Pouring ", "Moving ", "Backing up ", "Adopting ", "Running installer "]
            .contains { heading.hasPrefix($0) }
        return isInstalling ? 1 : nil
    }

    /// `Step 2 of 3 · Install`
    public var text: String? {
        position.map { "Step \($0 + 1) of \(Self.titles.count) · \(Self.titles[$0])" }
    }
}
