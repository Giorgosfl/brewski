import Foundation

/// What Homebrew wrote down when it installed something. It says where the item came from, also when
/// Homebrew itself won't tell any more because the source isn't approved.
struct Receipt {
    /// The full name of the source, for example `someone/tools`. Homebrew's own lists have one too.
    let source: String?
    /// Whether someone chose it. `nil` if it doesn't say.
    let wasChosen: Bool?
    let needs: [CatalogItem.ID]?

    /// - Parameters:
    ///   - name: The name of the folder it is in, so without the source.
    ///   - versions: Only for a tool. Each has a receipt of its own.
    static func read(_ kind: CatalogItem.Kind, name: String, versions: [String], homebrewFolder: String) -> Receipt? {
        // The names come from Homebrew, but may not lead to another folder.
        guard !([name] + versions).contains(where: { $0.contains("/") || $0.hasPrefix(".") }) else { return nil }
        let folder = URL(filePath: homebrewFolder)
        let files = switch kind {
        case .app: [folder.appending(path: "Caskroom/\(name)/.metadata/INSTALL_RECEIPT.json")]
        case .commandLineTool:
            versions.reversed().map { folder.appending(path: "Cellar/\(name)/\($0)/INSTALL_RECEIPT.json") }
        }
        let receipts = files.compactMap { file in
            (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }
        }
        guard !receipts.isEmpty else { return nil }
        let needs = receipts.compactMap { $0["runtime_dependencies"]?.list }
        let chosen = receipts.compactMap { $0["installed_on_request"]?.flag }
        return Receipt(
            source: receipts.lazy.compactMap { $0["source"]?["tap"]?.text }.first,
            wasChosen: chosen.isEmpty ? nil : chosen.contains(true),
            needs: kind == .app || needs.isEmpty ? nil : needs.joined().compactMap { need in
                need["full_name"]?.text.map { .init(kind: .commandLineTool, token: $0) }
            }
        )
    }

    /// The full name, if it came from an unofficial source.
    private func fullName(_ kind: CatalogItem.Kind, _ name: String) -> String? {
        source.flatMap { UnofficialItem(kind, "\($0)/\(name)")?.fullName }
    }

    /// For something Homebrew knows by name only.
    static func complete(_ item: InstalledItem, homebrewFolder: String) -> InstalledItem {
        guard let receipt = read(item.id.kind, name: item.id.token, versions: item.versions, homebrewFolder: homebrewFolder)
        else { return item }
        return item.with(
            item: receipt.fullName(item.id.kind, item.id.token).map(item.item.renamed),
            // Without a clear answer it counts as chosen, so it isn't hidden among the extras.
            isExtra: receipt.wasChosen == false && item.id.kind == .commandLineTool, needs: receipt.needs)
    }

    /// For an app that Homebrew describes without saying where it is from.
    static func addSource(to item: InstalledItem, homebrewFolder: String) -> InstalledItem {
        guard item.knowledge != .list, !item.id.token.contains("/"),
              let receipt = read(item.id.kind, name: item.id.token, versions: item.versions, homebrewFolder: homebrewFolder),
              let fullName = receipt.fullName(item.id.kind, item.id.token)
        else { return item }
        return item.with(item: item.item.renamed(fullName))
    }
}
