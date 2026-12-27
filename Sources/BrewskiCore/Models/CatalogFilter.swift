/// Which kinds of item the Browse list shows.
public enum CatalogFilter: String, CaseIterable, Hashable, Sendable {
    case all
    case apps
    case commandLineTools

    public func includes(_ kind: CatalogItem.Kind) -> Bool {
        switch self {
        case .all: true
        case .apps: kind == .app
        case .commandLineTools: kind == .commandLineTool
        }
    }
}
