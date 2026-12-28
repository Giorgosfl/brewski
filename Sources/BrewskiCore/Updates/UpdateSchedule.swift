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
}
