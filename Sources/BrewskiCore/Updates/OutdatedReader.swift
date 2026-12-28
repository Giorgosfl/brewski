import Foundation

/// Asks Homebrew what is outdated, going by the list of versions it has on this Mac. Only reads.
struct OutdatedReader: Sendable {
    let runner: BrewRunner

    @concurrent func read(includingSelfUpdating: Bool) async throws(UpdatesProblem) -> [OutdatedEntry] {
        let reading = await runner.read(.outdated(includingSelfUpdating: includingSelfUpdating))
        guard reading.outcome == .succeeded, !reading.isCutShort else { throw UpdatesProblem(reading) }
        do {
            return try Self.entries(from: reading.data)
        } catch {
            throw UpdatesProblem(
                report: JobReport("Homebrew's answer about updates makes no sense to Brewski."),
                words: BrewOutput(lines: reading.messages.lines + reading.lines))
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

/// Why looking for updates didn't work.
public struct UpdatesProblem: Error, Sendable {
    public let report: JobReport
    /// Everything Homebrew said about it.
    public let words: BrewOutput

    init(report: JobReport, words: BrewOutput) {
        self.report = report
        self.words = words
    }

    init(_ outcome: BrewOutcome, _ words: BrewOutput) {
        self.words = words
        if case .couldNotStart(let message) = outcome {
            report = JobReport("Homebrew couldn't be started: \(message).")
        } else if let problem = BrewProblem(in: words) {
            report = JobReport(problem.explanation, advice: problem.advice)
        } else {
            report = JobReport(words.quote)
        }
    }

    fileprivate init(_ reading: BrewReading) {
        self.init(reading.outcome, reading.messages)
    }
}
