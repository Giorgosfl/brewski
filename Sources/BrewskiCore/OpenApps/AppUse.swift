import Foundation

/// An app that is running on this Mac.
public struct OpenApp: Identifiable, Hashable, Sendable {
    /// The number of its process.
    public let id: Int32
    public let name: String
    /// Where it is on disk, with links followed.
    public let path: String?
    public let bundleID: String?
    /// Brewski never quits itself.
    public let isBrewski: Bool

    public init(id: Int32, name: String, path: String?, bundleID: String?, isBrewski: Bool) {
        self.id = id
        self.name = name
        self.path = path
        self.bundleID = bundleID
        self.isBrewski = isBrewski
    }

    /// Something inside another app, such as a helper. That goes along with the app it is in.
    var isPartOfAnother: Bool { path?.contains(".app/") == true }
}

/// Where an app is that is about to change, and what Homebrew does to it when it is open.
///
/// Goes by the place on disk, and by the identifiers that Homebrew itself uses. Never by the name:
/// another app can have the same one.
public struct AppUse: Hashable, Sendable {
    public let displayName: String
    /// Full paths, such as `/Applications/Keka.app`.
    let paths: [String]
    /// Homebrew asks these to quit, and goes on after ten seconds whether they did or not.
    let askedIDs: [String]
    /// Homebrew ends these without asking them anything.
    let forcedIDs: [String]
    /// After an update, Homebrew opens what it closed itself.
    let isUpdate: Bool

    public enum Handling: Hashable, Sendable {
        case forced
        case asked
        /// It stays open while its files change.
        case left
        case brewski
    }

    /// `nil` if it is another app.
    func handling(of app: OpenApp) -> Handling? {
        let isForced = Self.has(forcedIDs, app)
        let isAsked = Self.has(askedIDs, app)
        let isHere = app.path.map { path in
            paths.contains { URL(filePath: $0).resolvingSymlinksInPath().path == path }
        } ?? false
        guard isHere || (isForced || isAsked) && !app.isPartOfAnother else { return nil }
        if app.isBrewski { return .brewski }
        return isForced ? .forced : isAsked ? .asked : .left
    }

    private static func has(_ ids: [String], _ app: OpenApp) -> Bool {
        guard let own = app.bundleID?.lowercased() else { return false }
        // Homebrew lets a * stand for anything.
        return ids.contains { fnmatch($0.lowercased(), own, 0) == 0 }
    }
}

/// What to say about the apps that are open and about to change.
public struct OpenAppsNotice: Hashable, Sendable {
    /// Most important first.
    public let texts: [String]
    /// What the button is about. Empty when there is nothing for it to do.
    public let toQuit: [OpenApp]
    public let quitTitle: String
    /// Someone pressed the button, and it hasn't closed yet.
    public let isWaiting: Bool
    /// Going on isn't possible while this is open, because Homebrew would end it by force.
    public let mustQuitFirst: Bool

    /// `nil` when none of them are open.
    init?(_ uses: [AppUse], open: [OpenApp], asked: Set<OpenApp.ID>, refused: Set<OpenApp.ID>) {
        var found: [(app: OpenApp, name: String, handling: AppUse.Handling, isUpdate: Bool)] = []
        for app in open {
            for use in uses {
                guard let handling = use.handling(of: app) else { continue }
                found.append((app, use.displayName, handling, use.isUpdate))
                break
            }
        }
        guard !found.isEmpty else { return nil }

        func names(_ handling: AppUse.Handling, isUpdate: Bool? = nil) -> [String] {
            var names: [String] = []
            for one in found where one.handling == handling && (isUpdate == nil || one.isUpdate == isUpdate) {
                if !names.contains(one.name) { names.append(one.name) }
            }
            return names
        }
        func text(_ names: [String], _ one: String, _ several: String) -> String? {
            names.isEmpty ? nil : "\(names.asList) \(names.count == 1 ? "is open. \(one)" : "are open. \(several)")"
        }
        let refusedNames = found.filter { refused.contains($0.app.id) }.map(\.name)
        texts = [
            text(
                names(.forced),
                "Homebrew would end it by force, and what you haven't saved would be lost. Quit it first.",
                "Homebrew would end them by force, and what you haven't saved would be lost. Quit them first."),
            text(
                names(.asked, isUpdate: true),
                "Homebrew asks it to quit, and opens the new version afterwards. If it doesn't quit in 10 seconds, "
                    + "Homebrew goes on anyway. Save what you are doing first. If you quit it here, it stays closed.",
                "Homebrew asks them to quit, and opens the new versions afterwards. If one doesn't quit in 10 seconds, "
                    + "Homebrew goes on anyway. Save what you are doing first. If you quit them here, they stay closed."),
            text(
                names(.asked, isUpdate: false),
                "Homebrew asks it to quit. If it doesn't in 10 seconds, Homebrew goes on anyway. Save what you are doing first.",
                "Homebrew asks them to quit. If one doesn't in 10 seconds, Homebrew goes on anyway. Save what you are doing first."),
            text(
                names(.left),
                "Homebrew doesn't close it, and it may stop working properly while it is open. Save what you are doing and quit it first.",
                "Homebrew doesn't close them, and they may stop working properly while they are open. "
                    + "Save what you are doing and quit them first."),
            names(.brewski).isEmpty
                ? nil
                : "This is about Brewski itself, which stays open. Quit it and open it again once this is done.",
            refusedNames.isEmpty
                ? nil
                : "\(refusedNames.asList) \(refusedNames.count == 1 ? "is" : "are") still open. "
                    + "Look whether \(refusedNames.count == 1 ? "it asks" : "they ask") you something, for example about unsaved work.",
        ].compactMap(\.self)

        let toQuit = found.filter { $0.handling != .brewski }
        self.toQuit = toQuit.map(\.app)
        let toQuitNames = Set(toQuit.map(\.name))
        quitTitle = toQuitNames.count == 1 ? "Quit \(toQuit[0].name)" : "Quit These \(toQuitNames.count) Apps"
        isWaiting = toQuit.contains { asked.contains($0.app.id) }
        mustQuitFirst = found.contains { $0.handling == .forced }
    }
}
