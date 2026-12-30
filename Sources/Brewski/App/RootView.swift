import BrewskiCore
import SwiftUI

/// The window. The chosen section fills all of it, and the sidebar floats on top, so that the colour of
/// a page runs on underneath.
struct RootView: View {
    let homebrew: HomebrewModel
    let catalog: CatalogStore
    let navigation: Navigation
    let changes: Changes
    let ownUpdater: OwnUpdater

    /// What was chosen last in the list of a section, to find it back.
    @ViewState private var selections: [AppSection: CatalogItem.ID] = [:]

    /// Where what isn't meant to run on underneath the sidebar starts.
    private let besideSidebar = Look.Space.sidebar + 2 * Look.Space.edge

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                sectionContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Group {
                    slowNote
                    OwnUpdateBar(updater: ownUpdater, queue: changes.queue)
                    ActivityArea(queue: changes.queue)
                }
                .padding(.leading, besideSidebar)
            }
            Sidebar(navigation: navigation, changes: changes, homebrew: homebrew, version: ownUpdater.version)
            TopBar(navigation: navigation, changes: changes, isUsable: isUsable)
        }
        .background(Look.background)
        // The window has a title bar without anything in it but the three buttons. Content goes up to
        // the edge.
        .ignoresSafeArea()
        .toolbar {
            // Keeps the title bar high enough for the three buttons to be in place.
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
        .environment(\.openPage, openPage)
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
                    + "asking something in another window. You can wait, or try again."
            ) {
                Button("Try Again", action: changes.installed.startOver)
            }
        }
    }

    private var openPage: OpenPage { OpenPage(catalog: catalog, installed: changes.installed, navigation: navigation) }

    /// Browse doesn't need Homebrew. The others go on with what was read before it broke, but not when it
    /// is gone altogether.
    private var isUsable: Bool {
        if navigation.section == .browse || HomebrewHelp(homebrew) == nil { return true }
        return homebrew.status?.executable != nil && changes.installed.contents != nil
    }

    private var sectionContent: some View {
        HomebrewGate(homebrew: homebrew, changes: changes, isUsable: isUsable, inset: besideSidebar) {
            switch navigation.section {
            case .browse: BrowseView(catalog: catalog, changes: changes, navigation: navigation)
            case .installed: InstalledView(changes: changes, catalog: catalog, list: list(.installed))
            case .updates: UpdatesView(changes: changes, catalog: catalog, list: list(.updates))
            case .health: HealthView(changes: changes, catalog: catalog, homebrew: homebrew, list: list(.health))
            }
        }
    }

    private func list(_ section: AppSection) -> SectionList {
        SectionList(
            selection: Binding { selections[section] } set: { selections[section] = $0 },
            takesFocus: navigation.hasReturned, open: openPage.callAsFunction)
    }
}

/// What the list of a section needs to lead to the page of an item, and to be the same after coming back.
struct SectionList {
    let selection: Binding<CatalogItem.ID?>
    let takesFocus: Bool
    let open: (CatalogItem.ID) -> Void

    /// What the menu bar is about. Only a row that is in the list now: what was chosen is remembered longer.
    func chosen(in sections: [CatalogTable.Section]) -> CatalogItem? {
        guard let id = selection.wrappedValue else { return nil }
        return sections.lazy.flatMap(\.items).first { $0.id == id }
    }
}
