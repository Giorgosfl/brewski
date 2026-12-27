import BrewskiCore
import SwiftUI

extension View {
    /// Adds the search controls to Browse.
    func browseSearch(_ search: SearchModel) -> some View {
        modifier(BrowseSearchModifier(search: search))
    }
}

/// The search box and the switch between All, Apps and Command-line tools.
struct BrowseSearchModifier: ViewModifier {
    @Bindable var search: SearchModel
    @FocusState private var isSearching: Bool

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem {
                    FilterSwitch(filter: $search.filter)
                }
            }
            // The system search box brings its own clear button, and Escape empties it.
            .searchable(text: $search.text, placement: .toolbar, prompt: "Name or what it does")
            .searchFocused($isSearching)
            .background {
                Button("Find") { isSearching = true }
                    .keyboardShortcut("f")
                    .hidden()
            }
    }
}

extension CatalogFilter {
    var title: String {
        switch self {
        case .all: "All"
        case .apps: "Apps"
        case .commandLineTools: "Command-line tools"
        }
    }
}
