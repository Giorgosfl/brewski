import BrewskiCore
import SwiftUI

/// The window: sidebar on the left, the chosen section on the right.
struct RootView: View {
    let homebrew: HomebrewModel
    let catalog: CatalogStore
    let search: SearchModel
    let changes: Changes

    @ViewState private var navigation = Navigation()

    var body: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: $navigation.section) { section in
                Label(section.title, systemImage: section.symbol)
                    .badge(section == .updates ? changes.updates.count : 0)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 220)
            .safeAreaInset(edge: .bottom) {
                HomebrewStatusView(homebrew: homebrew)
            }
        } detail: {
            VStack(spacing: 0) {
                HomebrewGate(homebrew: homebrew, changes: changes, section: navigation.section ?? .browse) {
                    sectionContent
                }
                slowNote
                ActivityArea(queue: changes.queue)
            }
            .navigationTitle((navigation.section ?? .browse).title)
        }
        .environment(\.openPage, OpenPage(catalog: catalog, search: search, navigation: navigation))
        // With less than 660 beside the sidebar at its widest, macOS 26 and later take the switch in
        // Browse away while someone searches.
        .frame(minWidth: 880, minHeight: 480)
        .installQuestion(changes, lookAlikes: catalog.lookAlikes)
        .uninstallQuestion(changes, lookAlikes: lookAlikes)
        .updateQuestion(changes, lookAlikes: lookAlikes)
        .sourceQuestion(changes.approver)
        .environment(\.troubleHelp, TroubleHelp(homebrew: homebrew, changes: changes, navigation: navigation))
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

    /// Nearly everything waits for this, so it is said here and not in one section.
    @ViewBuilder private var slowNote: some View {
        if changes.installed.isTakingLong {
            NoteBar(
                "Homebrew still hasn't said what is installed. Another Homebrew command may be running, or macOS may be "
                    + "asking something in another window. You can wait, or try again.",
                isBusy: false,
                tryAgain: changes.installed.startOver)
        }
    }

    @ViewBuilder private var sectionContent: some View {
        switch navigation.section ?? .browse {
        case .browse:
            BrowseView(catalog: catalog, changes: changes, search: search, navigation: navigation)
        case .installed:
            InstalledView(changes: changes, catalog: catalog, homebrew: homebrew)
        case .updates:
            UpdatesView(changes: changes, catalog: catalog, homebrew: homebrew)
        case .health:
            HealthView(changes: changes, catalog: catalog, homebrew: homebrew)
        }
    }
}
