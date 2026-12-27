/// The entries in the sidebar.
enum AppSection: String, CaseIterable, Identifiable {
    case browse
    case installed
    case updates
    case health

    var id: Self { self }

    var title: String {
        switch self {
        case .browse: "Browse"
        case .installed: "Installed"
        case .updates: "Updates"
        case .health: "Health"
        }
    }

    var symbol: String {
        switch self {
        case .browse: "square.grid.2x2"
        case .installed: "checkmark.circle"
        case .updates: "arrow.triangle.2.circlepath"
        case .health: "heart"
        }
    }
}
