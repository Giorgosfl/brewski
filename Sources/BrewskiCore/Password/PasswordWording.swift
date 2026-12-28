/// Whether something needs the admin password, as far as that is known before it starts.
public enum PasswordNeed: Hashable, Sendable {
    /// Nothing says so. It can still turn out that way.
    case notKnown
    /// Homebrew has a step for it that needs the password if there is something to do for it.
    case probable
    /// Homebrew always asks for it.
    case certain

    /// For the question before it starts, or `nil` if there is nothing to say.
    /// - Parameter names: What needs it, if the question is about more than that.
    public func text(for names: [String]? = nil, account: Account = .current) -> String? {
        guard self != .notKnown else { return nil }
        let what = names?.asList ?? "This"
        let needs = (names?.count ?? 1) == 1 ? "needs" : "need"
        switch account {
        case .administrator:
            return "\(what) \(self == .certain ? needs : "will probably need") the admin password. "
                + "Brewski asks for it when it is time."
        case .standard:
            return "\(what) will probably not work. \(BrewProblem.needsAdministrator.explanation)"
        }
    }

    /// Why there is no point in starting, or `nil` if there is.
    func refusal(for account: Account) -> JobReport? {
        guard self == .certain, account == .standard else { return nil }
        let problem = BrewProblem.needsAdministrator
        return JobReport(problem.explanation, advice: problem.advice)
    }
}

extension BrewResult {
    /// For a report about something that was cancelled after it had begun.
    var stoppedText: String {
        switch stoppedAt {
        case .anyPoint: "It was stopped halfway."
        case .password: "It was cancelled when it asked for the password."
        case .administratorStep:
            "It was stopped halfway. One step ran as administrator, and that can't be stopped, so it was finished first."
        }
    }
}

extension PasswordRequest {
    /// The words in the box. `title` is that of the job, such as "Install Zoom".
    public struct Words: Hashable, Sendable {
        public let title: String
        public let explanation: String
        /// Only after a wrong one.
        public let problem: String?
        /// Next to the field.
        public let label: String
        public let promise: String
    }

    /// - Parameter user: The full name of whoever is logged in.
    public func words(for title: String, user: String) -> Words {
        Words(
            title: "“\(title)” needs \(question == nil ? "your password" : "an answer")",
            explanation: question.map { "What is asked for: “\($0)”" }
                ?? (isAnotherStep ? "It is needed once more, for another step. " : "")
                    + "Homebrew has to change something that only an administrator of this Mac can change. "
                    + "Type the password you log in to this Mac with.",
            problem: isRetry ? (question == nil ? "That password wasn't right. Try again." : "That wasn't right. Try again.") : nil,
            label: question == nil ? "Password of \(user)" : "Answer",
            promise: "Brewski passes it on once and doesn't keep it. Cancel stops “\(title)”."
        )
    }
}
