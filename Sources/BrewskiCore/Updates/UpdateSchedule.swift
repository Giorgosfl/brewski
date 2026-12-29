import Foundation

/// How often Brewski looks for updates by itself, while it is open.
public enum UpdateSchedule: String, CaseIterable, Sendable {
    case everySixHours, daily, weekly, onlyWhenAsked

    /// How old the list may get before Brewski looks by itself. `nil` if it never does.
    var interval: TimeInterval? {
        switch self {
        case .everySixHours: 6 * 60 * 60
        case .daily: 24 * 60 * 60
        case .weekly: 7 * 24 * 60 * 60
        case .onlyWhenAsked: nil
        }
    }

    /// How soon Brewski tries again by itself after a check that failed.
    static let retryInterval: TimeInterval = 30 * 60

    /// Whether Brewski may look by itself now.
    func isDue(last: Date?, lastAttempt: Date?, now: Date) -> Bool {
        guard let interval else { return false }
        func isRecent(_ date: Date?, _ interval: TimeInterval) -> Bool {
            // Not when it is in the future, because the clock was wrong then.
            date.map { (0..<interval).contains(now.timeIntervalSince($0)) } ?? false
        }
        return !isRecent(last, interval) && !isRecent(lastAttempt, Self.retryInterval)
    }
}
