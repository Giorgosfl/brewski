import BrewskiCore
import SwiftUI

/// Everything Homebrew has installed on this Mac. A row leads to the page of the item.
struct InstalledView: View {
    let changes: Changes
    let catalog: CatalogStore
    let list: SectionList

    @AppStorage("showsExtras") private var showsExtras = false

    private var installed: InstalledStore { changes.installed }

    var body: some View {
        SectionPage(title: "Installed", subtitle: subtitle) {
            // Nothing to see, because Brewski looks by itself whenever it changes something.
            Button("Look Again") { installed.startRefresh() }
                .keyboardShortcut("r")
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        } content: {
            if let contents = installed.contents {
                VStack(alignment: .leading, spacing: 0) {
                    if let problem = installed.problem {
                        TroubleNote(
                            consequence: "Couldn't check what is installed just now. This list may be out of date.",
                            title: "Check what is installed", trouble: problem, isBusy: installed.isRefreshing,
                            tryAgain: { installed.startRefresh() })
                            .padding(.trailing, Look.Space.trailing)
                            .padding(.bottom, 14)
                    }
                    self.contents(contents)
                }
            } else if let problem = installed.problem, !installed.isRefreshing {
                TroubleView(
                    title: "Couldn't check what is installed", consequence: "What you have installed is still there.",
                    trouble: problem, tryAgain: { installed.startRefresh() })
            } else {
                WaitingView(title: "Looking at what is installed…")
            }
        }
    }

    private var subtitle: String {
        guard let contents = installed.contents else { return "What Homebrew has put on this Mac" }
        let extras = contents.extras.count
        return [
            contents.isEmpty ? "What Homebrew has put on this Mac" : "\(contents.chosen.count.formatted()) chosen by you",
            extras == 0 ? nil : "\(extras.formatted()) \(extras == 1 ? "extra" : "extras") \(showsExtras ? "shown" : "hidden")",
            installed.isRefreshing ? "Looking again…" : nil,
        ].compactMap(\.self).joined(separator: " · ")
    }

    @ViewBuilder private func contents(_ contents: InstalledContents) -> some View {
        if contents.isEmpty {
            EmptyState(
                symbol: "shippingbox", title: "Nothing installed yet",
                message: "Apps and command-line tools you install with Homebrew appear here.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if contents.chosen.isEmpty, !showsExtras {
            EmptyState(
                symbol: "shippingbox", title: "Only extras are installed",
                message: "They came along with something, but you didn't choose any of them."
            ) {
                Button("Show Extras") { showsExtras = true }.buttonStyle(.look(.main, .sheet))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            CatalogTable(
                sections: sections(of: contents),
                lookAlikes: catalog.lookAlikes.union(contents.lookAlikes),
                installed: contents,
                purpose: .installed,
                changes: changes,
                selection: list.selection,
                takesFocus: list.takesFocus,
                label: "Installed",
                open: list.open
            )
            .listInPage()
        }
    }

    private func sections(of contents: InstalledContents) -> [CatalogTable.Section] {
        CatalogItem.Kind.allCases.map { kind in
            let items = contents.chosen.filter { $0.kind == kind }
            let waiting = items.filter(hasSomethingWaiting)
            let isSplit = !waiting.isEmpty && waiting.count < items.count
            return .init(
                title: kind == .app ? "Apps" : "Command-line tools",
                note: items.count.formatted() + (isSplit ? " · those with something waiting come first" : ""),
                items: isSplit ? waiting + items.filter { !hasSomethingWaiting($0) } : items)
        }.filter { !$0.items.isEmpty } + (showsExtras && !contents.extras.isEmpty ? [.init(
            title: "Extras",
            note: "\(contents.extras.count.formatted()) · they came along because something you chose needs them",
            items: contents.extras)] : [])
    }

    private func hasSomethingWaiting(_ item: CatalogItem) -> Bool {
        changes.updates.item(item.id) != nil || changes.phasingOut.report?.entry(item.id) != nil
    }
}
