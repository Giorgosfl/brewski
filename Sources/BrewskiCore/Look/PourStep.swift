/// One step of something that takes a while, drawn as a tube that fills up.
///
/// Only for steps that Homebrew really reports. It never says how far along one is, so there are no
/// percentages: a step is waiting, under way or done.
public struct PourStep: Hashable, Sendable {
    public enum State: Hashable, Sendable {
        case waiting, underWay, done
        /// It ended here.
        case stopped
    }

    public let title: String
    public let state: State

    public init(_ title: String, _ state: State) {
        self.title = title
        self.state = state
    }

    /// The steps with these titles, of which one is under way.
    ///
    ///     PourStep.steps(["Download", "Install", "Finish up"], at: 1)
    ///
    /// - Parameter position: The one under way, counted from 0. `nil` before the first starts, and the
    ///   number of steps when all are done.
    /// - Parameter isStopped: Whether it went wrong or was cancelled there.
    public static func steps(_ titles: [String], at position: Int?, isStopped: Bool = false) -> [PourStep] {
        titles.enumerated().map { index, title in
            guard let position else { return PourStep(title, .waiting) }
            if index == position { return PourStep(title, isStopped ? .stopped : .underWay) }
            return PourStep(title, index < position ? .done : .waiting)
        }
    }

    /// For VoiceOver, which gets all tubes as one thing.
    public static func summary(of steps: [PourStep]) -> String {
        if steps.isEmpty { return "" }
        if steps.allSatisfy({ $0.state == .done }) { return "Done" }
        guard let current = steps.firstIndex(where: { $0.state == .underWay || $0.state == .stopped }) else {
            return "Not started yet"
        }
        let step = "Step \(current + 1) of \(steps.count), \(steps[current].title)"
        return steps[current].state == .stopped ? "Stopped at step \(current + 1) of \(steps.count), \(steps[current].title)" : step
    }
}
