import Foundation

@testable import BrewskiCore

extension CatalogContents {
    init(items: [CatalogItem]) {
        self.init()
        addSaved(CatalogItem.Kind.allCases.map { kind in
            CatalogSnapshot(kind: kind, items: items.filter { $0.kind == kind }, checkedAt: Date())
        })
    }
}

extension CatalogItem {
    static func app(_ token: String, _ name: String? = nil, _ summary: String? = nil, isGoing: Bool = false) -> CatalogItem {
        CatalogItem(
            kind: .app, token: token, displayName: name ?? token, summary: summary,
            deprecation: isGoing ? Notice(reason: "discontinued") : nil)
    }

    static func tool(_ token: String, _ summary: String? = nil, isGone: Bool = false) -> CatalogItem {
        CatalogItem(
            kind: .commandLineTool, token: token, displayName: token, summary: summary,
            disabling: isGone ? Notice(reason: "discontinued") : nil)
    }
}
