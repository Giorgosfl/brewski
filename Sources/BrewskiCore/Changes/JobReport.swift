/// What became of a job, in plain words. The activity area shows it once the job has ended.
public struct JobReport: Hashable, Sendable {
    public let message: String
    /// What someone can do next, if there is anything.
    public let advice: String?
    /// The same, as far as Brewski can help with it.
    public let remedy: Remedy?

    public init(_ message: String, advice: String? = nil, remedy: Remedy? = nil) {
        self.message = message
        self.advice = advice
        self.remedy = remedy
    }

    /// For when nothing was started because of it.
    init(_ problem: BrewProblem) {
        self.init(problem.explanation, advice: problem.advice, remedy: problem.remedy)
    }

    /// Why a command didn't work: in Brewski's words if it knows the problem, and else in Homebrew's own.
    /// `nil` if it did work or someone stopped it, so neither ever gets an error message.
    init?(causeOf outcome: BrewOutcome, _ words: BrewOutput) {
        switch outcome {
        case .succeeded, .cancelled:
            return nil
        case .failed:
            self = BrewProblem(in: words).map(JobReport.init) ?? JobReport(words.quote)
        case .couldNotStart(let message):
            self.init(
                "Homebrew couldn't be started: \(message).",
                advice: "Brewski is looking for Homebrew again. Give it a moment, then try once more.")
        }
    }

    /// Everything it says, for where it is one piece of text.
    public var text: String { [message, advice].compactMap(\.self).joined(separator: " ") }
}

extension BrewResult {
    /// See `JobReport.init(causeOf:_:)`.
    var cause: JobReport? { JobReport(causeOf: outcome, output) }
    /// `nil` if it isn't one Brewski knows, or nothing went wrong.
    var problem: BrewProblem? { if case .failed = outcome { BrewProblem(in: output) } else { nil } }
}
