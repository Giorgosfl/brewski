import BrewskiCore
import SwiftUI

extension View {
    /// Adds the search controls to Browse.
    func browseSearch(_ search: SearchModel) -> some View {
        modifier(BrowseSearchModifier(search: search))
    }
}

/// Stub for issue 3: has the filter, still needs the search box.
struct BrowseSearchModifier: ViewModifier {
    @Bindable var search: SearchModel

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem {
                Picker("Show", selection: $search.filter) {
                    ForEach(CatalogFilter.allCases, id: \.self) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
            }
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
