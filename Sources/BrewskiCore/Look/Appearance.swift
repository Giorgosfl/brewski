import Foundation
import Observation

/// Light, dark, or the same as the rest of the Mac.
public enum Appearance: String, CaseIterable, Sendable {
    case system, light, dark
}

/// Which of the three was chosen. Remembered for the next time.
@MainActor @Observable
public final class AppearanceChoice {
    static let key = "appearance"

    public var current: Appearance {
        didSet {
            guard current != oldValue else { return }
            defaults.set(current.rawValue, forKey: Self.key)
            apply(current)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let apply: @MainActor (Appearance) -> Void

    /// - Parameter apply: Makes it so. Called straight away with what was remembered, and at every change.
    public init(defaults: UserDefaults = .standard, apply: @escaping @MainActor (Appearance) -> Void) {
        self.defaults = defaults
        self.apply = apply
        // Something unknown, for example from a newer version, counts as no choice.
        current = defaults.string(forKey: Self.key).flatMap(Appearance.init) ?? .system
        apply(current)
    }
}
