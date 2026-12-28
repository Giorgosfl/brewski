import BrewskiCore
import SwiftUI

/// The window: sidebar on the left, the chosen section on the right.
struct RootView: View {
    let homebrew: HomebrewModel
    let catalog: CatalogStore
    let search: SearchModel
    let changes: Changes

    @ViewState private var section: AppSection? = .browse

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: $section) { section in
                Label(section.title, systemImage: section.symbol)
                    .badge(section == .updates ? changes.updates.count : 0)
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
                ActivityArea(queue: changes.queue)
            }
            .navigationTitle((section ?? .browse).title)
        }
        .frame(minWidth: 860, minHeight: 480)
        .installQuestion(changes.installer, lookAlikes: catalog.lookAlikes)
        .uninstallQuestion(changes.uninstaller, lookAlikes: lookAlikes)
        .updateQuestion(changes.updater, changes.updates, lookAlikes: lookAlikes)
        .task { await homebrew.refresh() }
        // As soon as Homebrew is found, also when that is later than the start.
        .task(id: homebrew.runner) {
            await changes.installed.refresh()
            changes.checkForUpdatesIfDue()
        }
        // Loaded here, not in Browse, so changing section doesn't interrupt it.
        .task { await catalog.load() }
    }

    /// Also those that only exist among what is installed, for example from an unofficial source.
    private var lookAlikes: Set<CatalogItem.ID> {
        catalog.lookAlikes.union(changes.installed.contents?.lookAlikes ?? [])
    }

    @ViewBuilder private var sectionContent: some View {
        switch section ?? .browse {
        case .browse:
            BrowseView(catalog: catalog, changes: changes, search: search)
        case .installed:
            InstalledView(changes: changes, catalog: catalog, homebrew: homebrew)
        case .updates:
            UpdatesView(changes: changes, catalog: catalog, homebrew: homebrew)
        case .health:
            ComingSoonView(section: .health, message: "This is where you'll see anything that needs your attention, such as security problems.")
        }
    }
}
