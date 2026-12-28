import Foundation
import Observation

/// Which apps are open, and quitting them the normal way. The app has one, made in `AppDelegate`.
///
/// Quitting is only ever asked: the app can still say no, for example because of unsaved work. Nothing
/// goes on by itself afterwards, whether it worked or not.
@MainActor
@Observable
public final class OpenApps {
    public private(set) var all: [OpenApp] = []
    /// Asked to quit, and still open.
    private var asked: Set<OpenApp.ID> = []
    /// Still open some time after it was asked.
    private var refused: Set<OpenApp.ID> = []

    @ObservationIgnored private let find: @MainActor () -> [OpenApp]
    @ObservationIgnored private let askToQuit: @MainActor (OpenApp) -> Bool
    @ObservationIgnored private let patience: Duration

    /// - Parameters:
    ///   - find: Gives the apps that are open now.
    ///   - askToQuit: Asks an app to quit, never by force. Returns whether it could be asked.
    ///   - patience: How long an app gets before Brewski says that it is still open.
    public init(
        find: @escaping @MainActor () -> [OpenApp],
        askToQuit: @escaping @MainActor (OpenApp) -> Bool,
        patience: Duration = .seconds(10)
    ) {
        self.find = find
        self.askToQuit = askToQuit
        self.patience = patience
        look()
    }

    /// For when nothing can be known about it.
    public static var none: OpenApps { OpenApps(find: { [] }, askToQuit: { _ in false }) }

    /// For when an app was opened or closed.
    public func look() {
        let now = find()
        if now != all { all = now }
        let ids = Set(now.map(\.id))
        if !asked.isSubset(of: ids) { asked.formIntersection(ids) }
        if !refused.isSubset(of: ids) { refused.formIntersection(ids) }
    }

    /// `nil` when none of these are open.
    public func notice(for uses: [AppUse]) -> OpenAppsNotice? {
        uses.isEmpty ? nil : OpenAppsNotice(uses, open: all, asked: asked, refused: refused)
    }

    /// Looks again first. For the last moment before something starts.
    func mustQuitFirst(_ uses: [AppUse]) -> Bool {
        look()
        return notice(for: uses)?.mustQuitFirst == true
    }

    /// Asks these to quit, as with Quit in their own menu.
    public func quit(_ apps: [OpenApp]) {
        look()
        for app in apps where !app.isBrewski && all.contains(app) && !asked.contains(app.id) {
            refused.remove(app.id)
            guard askToQuit(app) else {
                refused.insert(app.id)
                continue
            }
            asked.insert(app.id)
            Task {
                try? await Task.sleep(for: patience)
                look()
                if asked.remove(app.id) != nil { refused.insert(app.id) }
            }
        }
    }
}
