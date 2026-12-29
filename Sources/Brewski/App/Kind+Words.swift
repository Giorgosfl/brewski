import BrewskiCore

extension CatalogItem.Kind {
    var title: String {
        switch self {
        case .app: "App"
        case .commandLineTool: "Command-line tool"
        }
    }

    var symbol: String {
        switch self {
        case .app: "macwindow"
        case .commandLineTool: "terminal"
        }
    }
}
