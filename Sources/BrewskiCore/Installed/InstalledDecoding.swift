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
                needs: known.contains { $0.needs != nil } ? known.flatMap { $0.needs ?? [] } : nil,
                knowledge: entry.isFromInstalledTool ? .ownCopy(isOfficial: entry.text(.tap) == "homebrew/core") : .list,
                oldNames: entry.names(.oldnames)
            )
        }
    }

    private struct Version: Decodable {
        let version: String
        let wasChosen: Bool?
        let needs: [CatalogItem.ID]?

        init(from decoder: any Decoder) throws {
            let entry = try decoder.container(keyedBy: CatalogDecoding.Key.self)
            version = try entry.name(.version)
            wasChosen = try? entry.decode(Bool.self, forKey: .installedOnRequest)
            needs = (try? entry.decode([CatalogDecoding.Tolerant<Need>].self, forKey: .runtimeDependencies))?
                .compactMap { $0.value.map { .init(kind: .commandLineTool, token: $0.name) } }
        }
    }

    private struct Need: Decodable {
        let name: String

        init(from decoder: any Decoder) throws {
            name = try decoder.container(keyedBy: CatalogDecoding.Key.self).name(.fullName)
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
                knowledge: entry.isFromInstalledApp ? .ownCopy(isOfficial: entry.text(.tap) == "homebrew/cask") : .list,
                oldNames: entry.names(.oldTokens)
            )
        }
    }
}

/// When no list has an item any more, Homebrew falls back on what it kept when it installed it. It
/// doesn't say so, but it shows in where the description comes from. Seen in Homebrew 7.
extension KeyedDecodingContainer where Key == CatalogDecoding.Key {
    /// From a list it is `Formula/c/cowsay.rb`. The copy is in the folder of the tool itself:
    /// `../../../../Cellar/cowsay/3.8/.brew/cowsay.rb`.
    fileprivate var isFromInstalledTool: Bool {
        text(.rubySourcePath)?.contains("/.brew/") == true
    }

    /// From a list it is `Casks/f/firefox.rb`. For the copy it is there, but empty.
    fileprivate var isFromInstalledApp: Bool {
        contains(.rubySourcePath) && text(.rubySourcePath) == nil
    }
}

extension CatalogItem {
    /// The same item under Homebrew's full name, which differs only for unofficial sources.
    func renamed(_ token: String) -> CatalogItem {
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
            disabling: disabling,
            updatesItself: updatesItself
        )
    }
}
