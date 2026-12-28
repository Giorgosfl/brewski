import BrewskiCore
import SwiftUI

/// For what there is a newer version, with the same details page as Browse.
struct UpdatesView: View {
    let changes: Changes
    let catalog: CatalogStore
    let homebrew: HomebrewModel

    @ViewState private var selection: CatalogItem.ID?

    private var updates: UpdateStore { changes.updates }
    private var updater: Updater { changes.updater }

    var body: some View {
        content
            .toolbar {
                ToolbarItem {
                    Button("Check for Updates", systemImage: "arrow.clockwise", action: check)
                        .keyboardShortcut("r")
                        .disabled(!updates.canCheck)
                        .help("Check for updates now")
                }
            }
            .onAppear(perform: changes.checkForUpdatesIfDue)
    }

    private func check() {
        updater.clearResults()
        updates.check()
    }

    @ViewBuilder private var content: some View {
        if case .missing = homebrew.status {
            // The banner above says where to get it.
            ContentUnavailableView(
                "Nothing to show without Homebrew",
                systemImage: "mug",
                description: Text("Once Homebrew is on this Mac, new versions of what you install with it appear here.")
            )
        } else if let items = updates.items, let installed = changes.installed.contents {
            VStack(spacing: 0) {
                header
                Divider()
                let sections = sections(items, installed)
                if sections.isEmpty {
                    nothingToUpdate.frame(maxHeight: .infinity)
                } else {
                    list(sections, installed)
                }
                note
            }
        } else if let problem = updates.readProblem, !changes.installed.isRefreshing {
            unavailable(problem.report.message)
        } else if changes.installed.problem != nil, !changes.installed.isRefreshing {
            unavailable("Homebrew didn't give a usable answer.")
        } else if case .notWorking = homebrew.status {
            ContentUnavailableView(
                "Couldn't look for updates",
                systemImage: "exclamationmark.triangle",
                description: Text("Homebrew isn't responding.")
            )
        } else {
            ProgressView("Looking for updates…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func unavailable(_ reason: String) -> some View {
        ContentUnavailableView {
            Label("Couldn't look for updates", systemImage: "exclamationmark.triangle")
        } description: {
            Text(reason)
        } actions: {
            Button("Try Again") { changes.installed.startRefresh() }
        }
    }

    // MARK: Above the list

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if updater.progress?.isOver == false { ProgressView().controlSize(.small) }
                    Text(headline).font(.headline)
                }
                .frame(height: 20)
                HStack(spacing: 6) {
                    if updates.isChecking { ProgressView().controlSize(.mini) }
                    Text(updates.isChecking ? "Checking for updates…" : lastChecked)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(height: 18)
                Toggle("Include all apps that update themselves", isOn: Binding(
                    get: { updates.includesSelfUpdating }, set: { updates.includesSelfUpdating = $0 }))
                    .toggleStyle(.checkbox)
                    .help(selfUpdatingHelp)
                    .accessibilityHint(selfUpdatingHelp)
                    .disabled(updater.progress?.isOver == false)
                    .padding(.top, 4)
            }
            Spacer()
            if updater.progress?.isOver == false {
                Button("Stop", action: updater.stop)
                    .disabled(updater.progress?.isStopping == true)
                    .help("Stop this update, and don't start the ones that wait")
            } else {
                Button("Update All", action: updater.askAboutAll)
                    .buttonStyle(.borderedProminent)
                    .disabled(updater.available.isEmpty)
                    .help("See what would change, and then update everything that isn't held")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private let selfUpdatingHelp = "Homebrew already lists the ones it can see are out of date. "
        + "The others have probably updated themselves already."

    private var headline: String {
        if let progress = updater.progress { return progress.text }
        return switch updates.count {
        case 0: "No updates"
        case 1: "1 update"
        case let count: "\(count.formatted()) updates"
        }
    }

    private var lastChecked: String {
        updates.lastChecked.map { "Last checked \($0.inWords)" } ?? "Not checked by Brewski yet"
    }

    private var nothingToUpdate: some View {
        Group {
            if updates.lastChecked == nil {
                ContentUnavailableView {
                    Label("No updates found yet", systemImage: "arrow.triangle.2.circlepath")
                } description: {
                    Text("Check for updates to get the newest list of versions.")
                } actions: {
                    Button("Check for Updates", action: check).disabled(!updates.canCheck)
                }
            } else {
                ContentUnavailableView(
                    "Everything is up to date",
                    systemImage: "checkmark.circle",
                    description: Text("New versions of what you installed appear here.")
                )
            }
        }
    }

    // MARK: The list

    private func sections(_ items: [OutdatedItem], _ installed: InstalledContents) -> [CatalogTable.Section] {
        let failures = updater.failures
        let failed = Set(failures.map(\.id))
        let here = items.filter { !failed.contains($0.id) }
        // Just after an approval was withdrawn, something can still be in both.
        let unapproved = installed.unapproved.filter { item in
            !failed.contains(item.id) && updater.result(of: item.id) == nil && !items.contains { $0.id == item.id }
        }
        return [
            CatalogTable.Section(title: "Didn't work", items: failures.map(\.item)),
            CatalogTable.Section(title: "Updates", items: here.filter { !$0.isHeld }.map(\.item)),
            CatalogTable.Section(title: "Held at their version", items: here.filter(\.isHeld).map(\.item)),
            // Homebrew says nothing about these, which would look as if they are up to date.
            CatalogTable.Section(title: "Not checked: source isn't approved", items: unapproved.map(\.item)),
            CatalogTable.Section(
                title: "Just updated",
                // Something even newer has turned up since: then it is in the list above.
                items: updater.results.filter { result in result.isUpdated && !items.contains { $0.id == result.id } }.map(\.item)
            ),
        ].filter { !$0.items.isEmpty }
    }

    private func list(_ sections: [CatalogTable.Section], _ installed: InstalledContents) -> some View {
        let selected = selection.flatMap { id in sections.lazy.flatMap(\.items).first { $0.id == id } }
        let lookAlikes = catalog.lookAlikes.union(installed.lookAlikes)
        return HSplitView {
            CatalogTable(
                sections: sections,
                lookAlikes: lookAlikes,
                installed: installed,
                purpose: .updates,
                changes: changes,
                place: .stays,
                selection: $selection
            )
            .frame(minWidth: 280, idealWidth: 360, maxWidth: 480, maxHeight: .infinity)
            ItemDetailView(
                item: selected.map { catalog.item($0.id) ?? $0 },
                showsToken: selected.map { $0.token.contains("/") || lookAlikes.contains($0.id) } ?? false,
                installed: selected.flatMap { installed.item($0.id) },
                changes: changes
            )
            .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(1)
        }
        // The details belong to a row, so they close when it is gone.
        .onChange(of: selected == nil) { _, isGone in
            if isGone { selection = nil }
        }
    }

    // MARK: Below the list

    @ViewBuilder private var note: some View {
        if let problem = updates.checkProblem {
            NoteBar(
                "Couldn't check for updates. This list may be out of date. "
                    + [problem.report.message, problem.report.advice].compactMap(\.self).joined(separator: " "),
                isBusy: !updates.canCheck,
                tryAgain: check
            )
        } else if updates.readProblem != nil || changes.installed.problem != nil {
            NoteBar(
                "Couldn't look at what is out of date just now. This list may not be right.",
                isBusy: changes.installed.isRefreshing
            ) {
                changes.installed.startRefresh()
            }
        }
    }
}
