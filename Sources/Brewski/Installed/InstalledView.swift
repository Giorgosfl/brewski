import BrewskiCore
import SwiftUI

/// Everything Homebrew has installed on this Mac, with the same details page as Browse.
struct InstalledView: View {
    let changes: Changes
    let catalog: CatalogStore
    let homebrew: HomebrewModel

    @AppStorage("showsExtras") private var showsExtras = false
    @ViewState private var selection: CatalogItem.ID?

    private var installed: InstalledStore { changes.installed }

    var body: some View {
        content
            .toolbar {
                ToolbarItem {
                    // Always enabled: pressing it while it is already looking does no harm.
                    Button("Refresh", systemImage: "arrow.clockwise") { installed.startRefresh() }
                        .keyboardShortcut("r")
                        .help("Look again at what is installed")
                }
            }
    }

    @ViewBuilder private var content: some View {
        if case .missing = homebrew.status {
            // The banner above says where to get it.
            ContentUnavailableView(
                "Nothing to show without Homebrew",
                systemImage: "mug",
                description: Text("Once Homebrew is on this Mac, what you install with it appears here.")
            )
        } else if let contents = installed.contents {
            if contents.isEmpty {
                VStack(spacing: 0) {
                    ContentUnavailableView(
                        "Nothing installed yet",
                        systemImage: "shippingbox",
                        description: Text("Apps and command-line tools you install with Homebrew appear here.")
                    )
                    .frame(maxHeight: .infinity)
                    problemNote
                }
            } else {
                list(of: contents)
            }
        } else if let problem = installed.problem, !installed.isRefreshing {
            ContentUnavailableView {
                Label("Couldn't check what is installed", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Homebrew didn't give a usable answer. What you have installed is still there.")
                if let details = problem.details {
                    Text(verbatim: details).font(.caption).textSelection(.enabled)
                }
            } actions: {
                Button("Try Again") { installed.startRefresh() }
            }
        } else if case .notWorking = homebrew.status {
            ContentUnavailableView(
                "Couldn't check what is installed",
                systemImage: "exclamationmark.triangle",
                description: Text("Homebrew isn't responding. What you have installed is still there.")
            )
        } else {
            ProgressView("Looking at what is installed…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(of contents: InstalledContents) -> some View {
        let selected = selection.flatMap(contents.item).flatMap { showsExtras || !$0.isExtra ? $0 : nil }
        return HSplitView {
            VStack(spacing: 0) {
                if !contents.extras.isEmpty {
                    extrasSwitch(count: contents.extras.count)
                    Divider()
                }
                if contents.chosen.isEmpty, !showsExtras {
                    ContentUnavailableView(
                        "Only extras are installed",
                        systemImage: "shippingbox",
                        description: Text("Turn on “Show extras” to see them.")
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    CatalogTable(
                        sections: sections(of: contents),
                        lookAlikes: catalog.lookAlikes.union(contents.lookAlikes),
                        installed: contents,
                        showsInstalledVersion: true,
                        changes: changes,
                        place: .stays,
                        selection: $selection
                    )
                }
                problemNote
            }
            .frame(minWidth: 280, idealWidth: 360, maxWidth: 480, maxHeight: .infinity)
            ItemDetailView(
                // The catalog is the same as in Browse. Not everything is in there.
                item: selected.map { catalog.item($0.id) ?? $0.item },
                showsToken: selected.map { showsToken($0, in: contents) } ?? false,
                installed: selected,
                changes: changes
            )
            .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(1)
        }
        // The details belong to a row, so they close when it is gone or hidden.
        .onChange(of: selected == nil) { _, isGone in
            if isGone { selection = nil }
        }
    }

    private func sections(of contents: InstalledContents) -> [CatalogTable.Section] {
        let chosen = CatalogTable.Section(title: "Chosen by you", items: contents.chosen)
        let extras = CatalogTable.Section(title: "Extras that came along", items: contents.extras)
        return [chosen, showsExtras ? extras : nil].compactMap(\.self).filter { !$0.items.isEmpty }
    }

    private func showsToken(_ item: InstalledItem, in contents: InstalledContents) -> Bool {
        // From an unofficial source: the full name says which.
        item.id.token.contains("/") || catalog.lookAlikes.contains(item.id) || contents.lookAlikes.contains(item.id)
    }

    private func extrasSwitch(count: Int) -> some View {
        HStack {
            Toggle("Show extras (\(count.formatted()))", isOn: $showsExtras)
                .toggleStyle(.checkbox)
                .help("Things that came along because something you chose needs them")
                .accessibilityHint("Things that came along because something you chose needs them")
            Spacer()
            if installed.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Looking again at what is installed")
            }
        }
        .frame(height: 20)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var problemNote: some View {
        if installed.problem != nil {
            NoteBar(
                "Couldn't check what is installed just now. This list may be out of date.",
                isBusy: installed.isRefreshing
            ) {
                installed.startRefresh()
            }
        }
    }
}
