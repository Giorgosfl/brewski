import Foundation

/// Asks Homebrew what is installed. Only reads.
struct InstalledReader: Sendable {
    let runner: BrewRunner

    @concurrent func read() async throws(InstalledProblem) -> InstalledContents {
        async let info = ask("info", "--installed", "--json=v2")
        async let toolList = ask("list", "--formula", "--versions")
        async let appList = ask("list", "--cask", "-1")

        let answer = await info
        guard answer.outcome == .succeeded else { throw InstalledProblem(answer) }
        guard let decoded = try? InstalledDecoding.items(from: answer.data) else {
            throw InstalledProblem(details: nil)
        }
        let folder = runner.executable.deletingLastPathComponent().deletingLastPathComponent().path
        let items = decoded.map { $0.with(item: $0.item.fillingIn(homebrewFolder: folder)) }
            .map { Receipt.addSource(to: $0, homebrewFolder: folder) }

        // `info` silently leaves out what Homebrew can't load any more, for example because its
        // source is gone or isn't approved. `list` looks at the folders and still has it.
        let known = InstalledContents(items)
        let others = await Self.lines(toolList).map { Self.item(.commandLineTool, name: $0[0], versions: Array($0[1...])) }
            + Self.lines(appList).map { Self.item(.app, name: $0[0], versions: []) }
        let missing = others.filter { known.item(named: $0.item.token, kind: $0.item.kind) == nil }
        let all = items + missing.map { Receipt.complete($0, homebrewFolder: folder) }

        // For the few that come from an unofficial source, whether that is approved.
        let sources = all.map { UnofficialItem($0.id) }
        let approvals = await Approvals.read(for: sources.compactMap(\.self), using: runner)
        guard !approvals.isEmpty else { return missing.isEmpty ? known : InstalledContents(all) }
        return InstalledContents(zip(all, sources).map { item, source in
            guard let source, let approval = approvals[source] else { return item }
            return item.with(source: ItemSource(item: source, approval: approval))
        })
    }

    private func ask(_ arguments: String...) async -> BrewReading {
        await runner.read(BrewCommand(arguments, environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"]))
    }

    /// The words on each line. Nothing if the command failed: the list is then only as complete
    /// as `info` made it.
    private static func lines(_ reading: BrewReading) -> [[String]] {
        guard reading.outcome == .succeeded else { return [] }
        return String(decoding: reading.data, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).map(String.init) }
            .filter { !$0.isEmpty }
    }

    private static func item(_ kind: CatalogItem.Kind, name: String, versions: [String]) -> InstalledItem {
        InstalledItem(
            item: CatalogItem(kind: kind, token: name, displayName: name),
            // In no particular order here, so with several there is no telling which is in use.
            version: versions.count == 1 ? versions[0] : nil,
            versions: versions,
            knowledge: .nothing
        )
    }
}

/// Why what is installed couldn't be read.
public struct InstalledProblem: Error, Hashable, Sendable {
    /// What Homebrew or the system said about it, if anything.
    public let details: String?

    init(details: String?) {
        self.details = details
    }

    fileprivate init(_ reading: BrewReading) {
        if case .couldNotStart(let message) = reading.outcome {
            details = message
        } else {
            details = reading.messages.lines.last { !$0.allSatisfy(\.isWhitespace) }
        }
    }
}
