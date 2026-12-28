import Foundation

/// Where installed things are on this Mac, for showing their icon and for on their page. Goes by what
/// Homebrew wrote down, and leaves out what isn't there.
public enum AppPlaces {
    /// The path of the app itself, for every app that is still where Homebrew put it.
    @concurrent public static func icons(of items: [InstalledItem], using runner: BrewRunner) async -> [CatalogItem.ID: String] {
        var places: [CatalogItem.ID: String] = [:]
        for item in items where item.id.kind == .app {
            places[item.id] = await app(of: item, using: runner)
        }
        return places
    }

    /// Where something is, and where its settings and data are.
    public struct Whereabouts: Hashable, Sendable {
        /// The app, or the folder of a command-line tool.
        public let place: String?
        /// Only what exists, by name.
        public let data: [String]
    }

    @concurrent public static func whereabouts(of item: InstalledItem, using runner: BrewRunner) async -> Whereabouts {
        switch item.id.kind {
        case .app:
            let targets = await AppRecord.data(of: item, using: runner)
            return Whereabouts(place: await app(of: item, using: runner), data: targets.filter(exists).sorted())
        case .commandLineTool:
            let folder = runner.executable.deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "Cellar/\(item.shortName)")
            let own = item.version.map { folder.appending(path: $0) } ?? folder
            return Whereabouts(place: [own, folder].map(\.path).first(where: exists), data: [])
        }
    }

    private static func app(of item: InstalledItem, using runner: BrewRunner) async -> String? {
        await AppRecord.places(of: [item], using: runner).keys.filter { $0.hasSuffix(".app") }.sorted().first(where: exists)
    }

    private static func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: (path as NSString).expandingTildeInPath)
    }
}

extension AppRecord {
    /// The files and folders with the settings and data of an app, as far as Homebrew names them one by one.
    fileprivate static func data(of item: InstalledItem, using runner: BrewRunner) async -> [String] {
        guard let steps = await read(for: item, using: runner)?.dataSteps else { return [] }
        return steps.filter { [.trash, .delete].contains($0.action) && !$0.isPattern }.map(\.target)
    }
}
