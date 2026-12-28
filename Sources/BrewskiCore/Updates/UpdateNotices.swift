import Foundation
import Observation

/// Shows notifications, or pretends to.
@MainActor
public protocol NotificationDesk: AnyObject {
    /// Whether macOS lets this app show any. `nil` if nobody was asked yet. Asks nothing.
    func isAllowed() async -> Bool?
    /// Has macOS ask, if it hasn't before.
    func ask() async -> Bool
    /// Takes the place of the one before.
    func show(title: String, text: String)
    func takeAway()
}

/// The notification that there are updates. Off until someone turns it on.
///
/// There is one after a check that found something new while Brewski wasn't in front. What someone could
/// already see in Brewski, or was told about before, isn't new.
@MainActor
@Observable
public final class UpdateNotices {
    /// Remembered.
    public private(set) var isOn: Bool
    /// Whether macOS doesn't let Brewski show any. Known after `turnOn()` or `lookAtPermission()`.
    public private(set) var isRefused = false
    /// While macOS is asking.
    public private(set) var isAsking = false

    @ObservationIgnored private let updates: UpdateStore
    @ObservationIgnored private let desk: any NotificationDesk
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let isInFront: @MainActor () -> Bool

    private static let isOnKey = "notifiesAboutUpdates"
    private static let knownKey = "knownUpdates"

    public init(
        updates: UpdateStore,
        desk: any NotificationDesk,
        defaults: UserDefaults = .standard,
        isInFront: @escaping @MainActor () -> Bool
    ) {
        self.updates = updates
        self.desk = desk
        self.defaults = defaults
        self.isInFront = isInFront
        isOn = defaults.bool(forKey: Self.isOnKey)
        updates.afterEveryCheck { [weak self] in self?.checked() }
    }

    /// The only moment at which macOS asks for permission. Stays off if that is refused.
    public func turnOn() async {
        guard !isOn, !isAsking else { return }
        isAsking = true
        let isAllowed = await desk.ask()
        isAsking = false
        isRefused = !isAllowed
        guard isAllowed else { return }
        set(true)
        // What is there now can be seen in the window.
        sawUpdates()
    }

    public func turnOff() {
        set(false)
        isRefused = false
        desk.takeAway()
    }

    /// It can be changed in System Settings at any time.
    public func lookAtPermission() async {
        guard isOn || isRefused else { return }
        isRefused = await desk.isAllowed() == false
    }

    /// Call it whenever someone comes to Brewski or leaves it: whatever is in the window then isn't new.
    public func sawUpdates() {
        guard isOn else { return }
        desk.takeAway()
        if let known = waiting { remember(known) }
    }

    private func set(_ isOn: Bool) {
        self.isOn = isOn
        defaults.set(isOn, forKey: Self.isOnKey)
    }

    private func checked() {
        guard isOn, let waiting else { return }
        let known = Set(defaults.object(forKey: Self.knownKey) as? [String] ?? [])
        remember(waiting)
        let new = waiting.filter { !known.contains(Self.name($0)) }
        guard !new.isEmpty, !isInFront() else { return }
        desk.show(
            title: new.count == 1 ? "1 new update" : "\(new.count.formatted()) new updates",
            text: "For \(new.map(\.item.displayName).asList). Nothing is installed until you say so.")
    }

    /// `nil` while that isn't certain. What is held isn't waiting for anyone.
    private var waiting: [OutdatedItem]? {
        guard updates.isSettled, updates.readProblem == nil else { return nil }
        return updates.items?.filter { !$0.isHeld }
    }

    private func remember(_ items: [OutdatedItem]) {
        defaults.set(items.map(Self.name), forKey: Self.knownKey)
    }

    /// An even newer version is something new again.
    private static func name(_ update: OutdatedItem) -> String {
        "\(update.id.kind.brewOption) \(update.id.token) \(update.newVersion)"
    }
}
