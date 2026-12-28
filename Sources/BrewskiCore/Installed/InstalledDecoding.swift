import Foundation

/// Reads the answer of `brew info --installed --json=v2`.
///
/// As with the catalog, only an entry without a usable name is dropped.
enum InstalledDecoding {
    /// Throws only if `data` isn't such an answer at all.
    static func items(from data: Data) throws -> [InstalledItem] {
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        return answer.formulae.compactMap(\.value?.item) + answer.casks.compactMap(\.value?.item)
    }

    private struct Answer: Decodable {
        let formulae: [CatalogDecoding.Tolerant<Formula>]
        let casks: [CatalogDecoding.Tolerant<Cask>]
    }

    private struct Formula: Decodable {
        let item: InstalledItem

        init(from decoder: any Decoder) throws {
            let formula = try CatalogDecoding.Formula(from: decoder).item
            let entry = try decoder.container(keyedBy: CatalogDecoding.Key.self)
            let installed = (try? entry.decode([CatalogDecoding.Tolerant<Version>].self, forKey: .installed)) ?? []
            let known = installed.compactMap(\.value)
            let versions = known.map(\.version)
            // Tools that macOS also has aren't linked. Then the newest one is used, which is last.
            let linked = entry.text(.linkedKeg)
            item = InstalledItem(
                item: formula.renamed(entry.text(.fullName) ?? formula.token),
                version: versions.contains { $0 == linked } ? linked : versions.last,
                versions: versions,
                isHeld: entry.flag(.pinned),
                // Without a clear answer it counts as chosen, so it isn't hidden among the extras.
                isExtra: !known.isEmpty && known.allSatisfy { $0.wasChosen == false },
                oldNames: entry.names(.oldnames)
            )
        }
    }

    private struct Version: Decodable {
        let version: String
        let wasChosen: Bool?

        init(from decoder: any Decoder) throws {
            let entry = try decoder.container(keyedBy: CatalogDecoding.Key.self)
            version = try entry.name(.version)
            wasChosen = try? entry.decode(Bool.self, forKey: .installedOnRequest)
        }
    }

    private struct Cask: Decodable {
        let item: InstalledItem

        init(from decoder: any Decoder) throws {
            let cask = try CatalogDecoding.Cask(from: decoder).item
            let entry = try decoder.container(keyedBy: CatalogDecoding.Key.self)
            // One text here, and not a list as for tools.
            let version = entry.text(.installed)
            item = InstalledItem(
                item: cask.renamed(entry.text(.fullToken) ?? cask.token),
                version: version,
                versions: [version].compactMap(\.self),
                isHeld: entry.flag(.pinned),
                updatesItself: entry.flag(.autoUpdates),
                oldNames: entry.names(.oldTokens)
            )
        }
    }
}

extension CatalogItem {
    /// The same item under Homebrew's full name, which differs only for unofficial sources.
    fileprivate func renamed(_ token: String) -> CatalogItem {
        guard token != self.token else { return self }
        return CatalogItem(
            kind: kind,
            token: token,
            displayName: displayName,
            summary: summary,
            version: version,
            homepage: homepage,
            dependencies: dependencies,
            caveats: caveats,
            deprecation: deprecation,
            disabling: disabling
        )
    }
}
