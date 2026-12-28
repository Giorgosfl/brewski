import BrewskiCore
import SwiftUI

/// What is installed and being dropped by Homebrew, with what that means and what to do about it.
struct PhasingOutView: View {
    let changes: Changes
    let catalog: CatalogStore
    let homebrew: HomebrewModel

    @ViewState private var selection: CatalogItem.ID?

    private var installed: InstalledStore { changes.installed }

    var body: some View {
        if case .missing = homebrew.status {
            // The banner above says where to get it.
            ContentUnavailableView(
                "Nothing to look at without Homebrew",
                systemImage: "mug",
                description: Text("Once Homebrew is on this Mac, you can see here whether it is dropping something you installed.")
            )
        } else if let report = changes.phasingOut.report, let contents = installed.contents, !report.isEmpty {
            VStack(spacing: 0) {
                header(report)
                Divider()
                list(report, contents)
                note(report)
            }
        } else if let report = changes.phasingOut.report, isCurrent {
            nothingFound(report)
        } else {
            InstalledUnknownView(
                changes: changes, homebrew: homebrew,
                consequence: "Without that, Brewski can't tell whether something is being phased out.")
        }
    }

    /// Whether what is known is about now. Finding nothing in an old answer means nothing.
    private var isCurrent: Bool { installed.problem == nil && homebrew.runner != nil }

    // MARK: Nothing found

    private func nothingFound(_ report: PhasingOutReport) -> some View {
        VStack(spacing: 0) {
            if installed.contents?.isEmpty == true {
                ContentUnavailableView(
                    "Nothing installed yet",
                    systemImage: "shippingbox",
                    description: Text("When Homebrew drops something you installed with it, you can see that here.")
                )
                .frame(maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label(report.headline, systemImage: "hourglass")
                } description: {
                    VStack(spacing: 10) {
                        Text("Now and then Homebrew drops something, for example because nobody looks after it any more. "
                            + "If that happens to something you have installed, it appears here.")
                        if let unclear = report.unclearText { Text(unclear).foregroundStyle(.primary) }
                        Text(howRecent)
                    }
                    .frame(maxWidth: 520)
                }
                .frame(maxHeight: .infinity)
            }
            note(report)
        }
    }

    /// The answer is only as good as the list it comes from.
    private var howRecent: String {
        changes.updates.lastChecked.map { "Based on the list Homebrew got \($0.inWords)." }
            ?? "Based on the last list Homebrew got. Checking for updates gets the newest one."
    }

    // MARK: Above the list

    private func header(_ report: PhasingOutReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(report.headline).font(.headline).accessibilityAddTraits(.isHeader)
            if !report.unavailable.isEmpty { explanation(of: .unavailable) }
            if !report.phasingOut.isEmpty { explanation(of: .phasingOut) }
            if let unclear = report.unclearText {
                Text(unclear).font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func explanation(of stage: PhasingOutStage) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: stage.symbol)
                .foregroundStyle(stage.tint)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text("\(Text("\(stage.title):").fontWeight(.medium)) \(stage.explanation)")
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    // MARK: The list

    private func sections(_ report: PhasingOutReport) -> [CatalogTable.Section] {
        [(PhasingOutStage.unavailable, report.unavailable), (.phasingOut, report.phasingOut)].compactMap { stage, items in
            items.isEmpty ? nil : .init(title: "\(stage.title) (\(items.count.formatted()))", items: items)
        }
    }

    private func list(_ report: PhasingOutReport, _ contents: InstalledContents) -> some View {
        let selected = selection.flatMap(report.entry)
        let lookAlikes = catalog.lookAlikes.union(contents.lookAlikes)
        return HSplitView {
            CatalogTable(
                sections: sections(report),
                lookAlikes: lookAlikes,
                installed: contents,
                purpose: .phasingOut,
                changes: changes,
                place: .stays,
                selection: $selection
            )
            .frame(minWidth: 280, idealWidth: 360, maxWidth: 480, maxHeight: .infinity)
            PhasingOutDetailView(
                entry: selected,
                showsToken: selected.map { $0.id.token.contains("/") || lookAlikes.contains($0.id) } ?? false,
                changes: changes
            )
            .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(1)
        }
        .chosenItem(selected?.installed.item)
        // The details belong to a row, so they close when it is gone.
        .onChange(of: selected == nil) { _, isGone in
            if isGone { selection = nil }
        }
    }

    // MARK: Below the list

    @ViewBuilder private func note(_ report: PhasingOutReport) -> some View {
        if !isCurrent {
            TroubleNote(
                consequence: "Couldn't check what is installed just now. This may be out of date.",
                title: "Check what is installed", trouble: installed.problem, isBusy: installed.isRefreshing,
                tryAgain: { installed.startRefresh() })
        } else if !report.unclear.isEmpty, !catalog.contents.missingKinds.isEmpty {
            // With the list, it may turn out what became of them.
            TroubleNote(
                consequence: "Couldn't get Homebrew's official list, so this may not be complete.",
                title: "Get the list of apps and tools", trouble: catalog.contents.trouble, isBusy: catalog.isLoading
            ) {
                Task { await catalog.load() }
            }
        }
    }
}
