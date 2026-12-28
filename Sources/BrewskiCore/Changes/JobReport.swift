/// What became of a job, in plain words. The activity area shows it once the job has ended.
public struct JobReport: Hashable, Sendable {
    public let message: String
    /// What someone can do next, if there is anything.
    public let advice: String?

    public init(_ message: String, advice: String? = nil) {
        self.message = message
        self.advice = advice
    }
}
