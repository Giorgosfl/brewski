import BrewskiCore
import SwiftUI

/// The window: sidebar on the left, the chosen section on the right.
struct RootView: View {
    let homebrew: HomebrewModel
    let catalog: CatalogStore
    let search: SearchModel
    let queue: BrewQueue

    @ViewState private var section: AppSection? = .browse

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: $section) { section in
                Label(section.title, systemImage: section.symbol)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
            .safeAreaInset(edge: .bottom) {
                HomebrewStatusView(homebrew: homebrew)
            }
        } detail: {
            VStack(spacing: 0) {
                HomebrewProblemBanner(homebrew: homebrew)
                sectionContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ActivityArea(queue: queue)
            }
            .navigationTitle((section ?? .browse).title)
        }
        .frame(minWidth: 860, minHeight: 480)
        .task { await homebrew.refresh() }
        // Loaded here, not in Browse, so changing section doesn't interrupt it.
        .task { await catalog.load() }
    }

    @ViewBuilder private var sectionContent: some View {
        switch section ?? .browse {
        case .browse:
            BrowseView(catalog: catalog, search: search)
        case .installed:
            ComingSoonView(section: .installed, message: "This is where you'll see everything Homebrew has installed on your Mac.")
        case .updates:
            ComingSoonView(section: .updates, message: "This is where you'll find new versions of what you've installed.")
        case .health:
            ComingSoonView(section: .health, message: "This is where you'll see anything that needs your attention, such as security problems.")
        }
    }
}
