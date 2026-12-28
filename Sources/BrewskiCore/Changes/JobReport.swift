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
}
