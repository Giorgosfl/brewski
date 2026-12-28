import BrewskiCore
import SwiftUI

/// The window. The chosen section fills all of it, and the sidebar floats on top, so that the colour of
/// a page runs on underneath.
struct RootView: View {
    let homebrew: HomebrewModel
    let catalog: CatalogStore
    let navigation: Navigation
    let changes: Changes

    /// Where what isn't meant to run on underneath the sidebar starts.
    private let besideSidebar = Look.Space.sidebar + 2 * Look.Space.edge

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                sectionContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Group {
                    slowNote
                    ActivityArea(queue: changes.queue)
                }
                .padding(.leading, besideSidebar)
            }
            Sidebar(navigation: navigation, changes: changes, homebrew: homebrew)
            if navigation.section == .browse { BrowseBar(navigation: navigation) }
        }
        .background(Look.background)
        // The window has a title bar without anything in it but the three buttons. Content goes up to
        // the edge.
        .ignoresSafeArea()
        .toolbar {
            // Keeps the title bar equally high in every section, so the three buttons stay in place, and what
            // a section adds on the right.
            if #available(macOS 26, *) {
                ToolbarItem { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarSpacer(.flexible)
            } else {
                ToolbarItem { Spacer() }
            }
        }
        .toolbarBackground(.hidden, for: .windowToolbar)
        .foregroundStyle(Look.text)
        .environment(\.openPage, OpenPage(catalog: catalog, navigation: navigation))
        .frame(minWidth: Look.smallestWindow.width, minHeight: Look.smallestWindow.height)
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
        .task(id: changes.installed.contents) {
            guard let runner = homebrew.runner, let contents = changes.installed.contents else { return }
            await AppIcons.shared.find(contents.items, using: runner)
        }
        // Loaded here, not in Browse, so changing section doesn't interrupt it. Again as soon as there
        // is a connection.
        .task(id: Connection.shared.isOffline) {
            async let catalog: Void = catalog.load()
            async let popular: Void = self.catalog.popular.refresh()
            _ = await (catalog, popular)
        }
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
        switch navigation.section {
        case .browse:
            // Below, because the page itself goes up to the top edge.
            HomebrewGate(homebrew: homebrew, changes: changes, section: .browse, bannerEdge: .bottom, bannerInset: besideSidebar) {
                BrowseView(catalog: catalog, changes: changes, navigation: navigation)
            }
        case .installed:
            section { InstalledView(changes: changes, catalog: catalog, homebrew: homebrew) }
        case .updates:
            section { UpdatesView(changes: changes, catalog: catalog, homebrew: homebrew) }
        case .health:
            section { HealthView(changes: changes, catalog: catalog, homebrew: homebrew) }
        }
    }

    /// A section that doesn't know about the floating parts, and gets a place of its own beside them.
    private func section(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(navigation.section.title)
                .look(.pageTitle)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, 20)
                .frame(height: Look.Space.top - 4)
            HomebrewGate(homebrew: homebrew, changes: changes, section: navigation.section) { content() }
        }
        .padding(.leading, besideSidebar)
    }
}
