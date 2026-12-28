import BrewskiCore
import Observation
import SwiftUI

/// Where in the app someone is.
@Observable
final class Navigation {
    private(set) var section = AppSection.browse
    let search: SearchModel
    /// Which page is open in Browse. Kept while another section is shown.
    let browse: BrowseHistory
    /// To the list in Browse that is on screen.
    let list = ListLink()
    /// Goes up when the search box has to become active.
    private(set) var searchRequests = 0

    /// Where an item was opened from, to go back to.
    @ObservationIgnored private var origin: AppSection?

    init() {
        let search = SearchModel()
        self.search = search
        browse = BrowseHistory(search: search)
    }

    /// Browse goes back to its opening page if it is there already, as people expect of a second click.
    func show(_ section: AppSection) {
        if section == .browse, self.section == .browse { browse.goHome() }
        self.section = section
    }

    func open(_ id: CatalogItem.ID) {
        if section != .browse { origin = section }
        browse.open(id, isFromElsewhere: section != .browse)
        section = .browse
    }

    var canGoBack: Bool { section == .browse && browse.canGoBack }

    func goBack() {
        guard canGoBack else { return }
        if browse.goBack(), let origin { section = origin }
    }

    func startSearching() {
        section = .browse
        searchRequests += 1
    }
}

/// Opens the details page of something in Browse, from anywhere in the window:
///
///     @Environment(\.openPage) private var openPage
///     openPage?(id)
///
/// `nil` outside the window's own views, such as in a question or in the row of a table.
struct OpenPage {
    let catalog: CatalogStore
    let navigation: Navigation

    /// Does nothing for what isn't in the catalog, because there is no page for that.
    func callAsFunction(_ id: CatalogItem.ID) {
        guard catalog.item(id) != nil else { return }
        navigation.open(id)
    }
}

// Written out, because `@Entry` doesn't compile without Xcode.
private struct OpenPageKey: EnvironmentKey {
    static let defaultValue: OpenPage? = nil
}

extension EnvironmentValues {
    var openPage: OpenPage? {
        get { self[OpenPageKey.self] }
        set { self[OpenPageKey.self] = newValue }
    }
}

/// What the menu bar offers for getting around.
struct NavigationCommands: Commands {
    let navigation: Navigation
    let catalog: CatalogStore
    let homebrew: HomebrewModel
    let changes: Changes

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                Button(section.title) { navigation.show(section) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
            }
            Divider()
            Button("Back") { navigation.goBack() }
                .keyboardShortcut("[")
                .disabled(!navigation.canGoBack)
            Button("Refresh", action: refresh)
                .keyboardShortcut("r")
                .disabled(navigation.section == .updates && !changes.updates.canCheck)
            Divider()
        }
        CommandGroup(after: .textEditing) {
            Button("Find") { navigation.startSearching() }.keyboardShortcut("f")
        }
    }

    /// Gets the newest of what is on screen. In Health that is only what is installed: the security check
    /// sends something out, so it has its own button.
    private func refresh() {
        if navigation.section == .updates {
            changes.updater.clearResults()
            changes.updates.check()
            return
        }
        homebrew.lookAgain()
        changes.installed.startRefresh()
        guard navigation.section == .browse else { return }
        Task { await catalog.load() }
        Task { await catalog.popular.refresh() }
    }
}
