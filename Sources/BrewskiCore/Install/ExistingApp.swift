import Foundation

/// An app that is already where Homebrew wants to put one, although Homebrew didn't install it.
///
/// Homebrew can take it over: then the app and its settings stay, and Homebrew looks after it from then
/// on. It calls that adopting. The other way, `--force`, would replace the app, and Brewski never does that.
public struct ExistingApp: Hashable, Sendable {
    /// For example `Keka.app`.
    public let name: String
    public let path: String
    /// As its Info window in Finder shows it. `nil` if it doesn't say.
    public let version: String?
    public let isFromAppStore: Bool
    public let comparison: Comparison

    /// Homebrew only takes over exactly what it would install itself, because it looks at the version.
    public enum Comparison: Hashable, Sendable {
        /// It doesn't look for an app that updates itself.
        case notCompared
        case same
        /// - Parameter newest: The version Homebrew would install.
        case different(newest: String)
        case unknown
    }
}

/// Whatever is where Homebrew wants to put something.
enum Obstacle: Hashable, Sendable {
    case app(ExistingApp)
    /// Homebrew installed this app too, as another item.
    case installed(path: String, by: String)
    /// Not an app, or only a link to one.
    case other(path: String)

    var path: String {
        switch self {
        case .app(let app): app.path
        case .installed(let path, _), .other(let path): path
        }
    }
}

extension AppDescription {
    /// Looks on disk whether something is in the way. Changes nothing.
    /// - Parameter owners: The apps Homebrew has installed, by where they are.
    func obstacles(owners: [String: String]) -> [Obstacle] {
        targets.compactMap { target in
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: target.path) else { return nil }
            if let owner = owners[target.path] { return .installed(path: target.path, by: owner) }
            let isFolder = attributes[.type] as? FileAttributeType == .typeDirectory
            let bundle = URL(filePath: target.path)
            let plist = bundle.appending(path: "Contents/Info.plist")
            guard target.isApp, isFolder, FileManager.default.fileExists(atPath: plist.path) else { return .other(path: target.path) }
            // Not `Bundle`, which remembers what it read even after the app has changed.
            let info = (try? Data(contentsOf: plist)).flatMap {
                try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any]
            }
            let own = (info?["CFBundleShortVersionString"] as? String) ?? (info?["CFBundleVersion"] as? String)
            return .app(ExistingApp(
                name: bundle.lastPathComponent,
                path: target.path,
                version: own,
                isFromAppStore: FileManager.default.fileExists(atPath: bundle.appending(path: "Contents/_MASReceipt").path),
                comparison: comparison(with: own)
            ))
        }
    }

    private func comparison(with own: String?) -> ExistingApp.Comparison {
        if updatesItself { return .notCompared }
        guard let own, let version, version != "latest" else { return .unknown }
        // Homebrew can have the build after a comma.
        let newest = CatalogItem.friendly(version)
        return newest == own ? .same : .different(newest: newest)
    }
}

extension InstallPlan {
    /// What to say before Homebrew takes something over, most important first. Empty if nothing is in the way.
    /// - Parameter name: Of the item itself.
    public func takeOverTexts(for name: String) -> [String] {
        guard let first = existing.first else { return [] }
        let isOne = existing.count == 1
        let places = existing.map { app in "\(app.path)\(app.version.map { ", version \($0)" } ?? "")" }
        let different = existing.compactMap { app -> (ExistingApp, String)? in
            if case .different(let newest) = app.comparison { (app, newest) } else { nil }
        }
        return [
            isOne
                ? "\(first.name) is already on this Mac, but Homebrew didn't put it there: \(places[0])."
                : "These are already on this Mac, but Homebrew didn't put them there: \(places.asList).",
            "Homebrew can take \(isOne ? "it" : "them") over. The \(isOne ? "app stays as it is, and so do its" : "apps stay as they are, and so do their") "
                + "settings. From then on Homebrew looks after \(isOne ? "it" : "them"), so you can update and uninstall "
                + "\(isOne ? "it" : "them") here.",
            different.isEmpty ? nil : different.map { app, newest in
                "Homebrew only takes over the exact version it would install itself. For \(app.name) that is \(newest)"
                    + "\(app.version.map { ", and yours is \($0)" } ?? ""). So it will probably refuse, and then nothing changes."
            }.joined(separator: " "),
            different.isEmpty
                ? nil
                : "Instead, you can update the app itself to that version first. Or move it to the Trash and then install \(name) here. "
                    + "Its settings stay.",
            existing.contains { $0.comparison == .notCompared }
                ? "\(isOne ? "It updates itself, so" : "Some update themselves. For those") Homebrew doesn't mind which version you have."
                : nil,
            existing.contains { $0.comparison == .unknown }
                ? "Homebrew compares it with the version it would install itself, and refuses if they differ. Then nothing changes."
                : nil,
            existing.contains(where: \.isFromAppStore)
                ? "\(isOne ? "It comes" : "Some come") from the App Store, which already updates it. There is usually no reason to take that over."
                : nil,
        ].compactMap(\.self)
    }
}

extension JobReport {
    /// For what can't be installed because of what is there already. `nil` if it can.
    init?(_ obstacles: [Obstacle]) {
        for obstacle in obstacles {
            switch obstacle {
            case .app: continue
            case .installed(let path, let owner):
                self.init(
                    "\(path) is already on this Mac, and it belongs to \(owner), which you installed with Homebrew.",
                    advice: "They can't both be there. Uninstall \(owner) first if you want this one instead.")
                return
            case .other(let path):
                self.init(BrewProblem.alreadyThere(path: path))
                return
            }
        }
        return nil
    }
}
