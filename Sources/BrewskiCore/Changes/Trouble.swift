/// Something that didn't work, for anything that isn't a job in the queue: reading what is installed,
/// looking for updates, the catalog. A job says the same with its `report` and `output`.
///
/// Only what there is to say. How it is drawn is up to the app, which has the same views for all of them.
public struct Trouble: Error, Sendable {
    /// What is wrong and what someone can do about it, in plain words.
    public let report: JobReport
    /// Everything that was said about it, word for word.
    public let words: BrewOutput

    init(_ report: JobReport, _ words: BrewOutput) {
        self.report = report
        self.words = words
    }

    /// For a command that only reads, and didn't.
    init(_ reading: BrewReading) {
        // Its answer isn't meant for people, so it only counts when there is nothing else.
        let words = reading.messages.lines.contains { !$0.allSatisfy(\.isWhitespace) } ? reading.messages : reading.words
        self.init(reading.outcome, words)
    }

    init(_ outcome: BrewOutcome, _ words: BrewOutput) {
        self.init(
            JobReport(causeOf: outcome, words) ?? JobReport("Homebrew's answer isn't complete.", advice: Self.askAgain), words)
    }

    static let askAgain = "Try again. If it keeps happening, the details show what Homebrew said."
}
