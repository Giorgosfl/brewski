import Foundation

/// Asks Homebrew what is outdated, going by the list of versions it has on this Mac. Only reads.
struct OutdatedReader: Sendable {
    let runner: BrewRunner

    @concurrent func read(includingSelfUpdating: Bool) async throws(Trouble) -> [OutdatedEntry] {
        let reading = await runner.read(.outdated(includingSelfUpdating: includingSelfUpdating))
        guard reading.outcome == .succeeded, !reading.isCutShort else { throw Trouble(reading) }
        do {
            return try Self.entries(from: reading.data)
        } catch {
            throw Trouble(
                JobReport("Homebrew's answer about updates makes no sense to Brewski.", advice: Trouble.askAgain),
                reading.words)
        }
    }

    /// Fails if anything in it can't be read. An update that is left out without a word looks like
    /// something that is up to date.
    static func entries(from data: Data) throws -> [OutdatedEntry] {
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        return try answer.formulae.map { try $0.entry(.commandLineTool) } + answer.casks.map { try $0.entry(.app) }
    }

    private struct Answer: Decodable {
        let formulae: [Entry]
        let casks: [Entry]
    }

    private struct Entry: Decodable {
        let name: String
        let installed_versions: [String]
        let current_version: String
        let pinned: Bool

        func entry(_ kind: CatalogItem.Kind) throws -> OutdatedEntry {
            guard !name.isEmpty, !current_version.isEmpty else { throw CocoaError(.coderInvalidValue) }
            return OutdatedEntry(
                kind: kind, name: name, installedVersions: installed_versions, newVersion: current_version, isHeld: pinned)
        }
    }
}
