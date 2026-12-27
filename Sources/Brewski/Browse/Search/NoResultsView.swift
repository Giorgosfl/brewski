import SwiftUI

/// Shown in place of the list when nothing matches. Stub for issue 3.
struct NoResultsView: View {
    let search: SearchModel

    var body: some View {
        ContentUnavailableView("Nothing found", systemImage: "magnifyingglass")
    }
}
