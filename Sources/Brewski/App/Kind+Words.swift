import BrewskiCore

extension CatalogItem.Kind {
    var title: String {
        switch self {
        case .app: "App"
        case .commandLineTool: "Command-line tool"
        }
    }

    var pluralTitle: String {
        switch self {
        case .app: "Apps"
        case .commandLineTool: "Command-line tools"
        }
    }

    var symbol: String {
        switch self {
        case .app: "macwindow"
        case .commandLineTool: "terminal"
        }
    }
}
