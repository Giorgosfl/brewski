import BrewskiCore
import SwiftUI

/// What is installed and being dropped by Homebrew, with what that means and what to do about it.
struct PhasingOutView: View {
    let changes: Changes
    let catalog: CatalogStore
    let homebrew: HomebrewModel
    let list: SectionList

    @Environment(\.openPage) private var openPage

    private var installed: InstalledStore { changes.installed }

    var body: some View {
        if let report = changes.phasingOut.report, !report.isEmpty || isCurrent {
            SectionPage(title: title(report), subtitle: subtitle(report)) {
                VStack(alignment: .leading, spacing: 0) {
                    note(report).padding(.trailing, Look.Space.trailing).padding(.top, 14)
                    if report.isEmpty {
                        nothingFound(report).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        table(report)
                    }
                }
            }
        } else {
            SectionPage(title: "Phasing out", subtitle: "What Homebrew is going to stop offering") {
                InstalledUnknownView(
                    changes: changes, consequence: "Without that, Brewski can't tell whether something is being phased out.")
            }
        }
    }

    /// Whether what is known is about now. Finding nothing in an old answer means nothing.
    private var isCurrent: Bool { installed.problem == nil && homebrew.runner != nil }

    private var isNothingInstalled: Bool { installed.contents?.isEmpty == true }

    private func title(_ report: PhasingOutReport) -> String { isNothingInstalled ? "Phasing out" : report.headline }

    private func subtitle(_ report: PhasingOutReport) -> String {
        guard !report.isEmpty else { return isNothingInstalled ? "What Homebrew is going to stop offering" : "Phasing out · \(howRecent)" }
        return switch (report.unavailable.isEmpty, report.phasingOut.isEmpty) {
        case (true, _): "Phasing out · Homebrew is going to stop offering this. It still works today."
        case (_, true): "Phasing out · Homebrew has stopped offering this. What you have still works today."
        default: "Phasing out · Homebrew is retiring these or has stopped offering them. They still work today."
        }
    }

    /// The answer is only as good as the list it comes from.
    private var howRecent: String {
        changes.updates.lastChecked.map { "Based on the list Homebrew got \($0.inWords)." }
            ?? "Based on the last list Homebrew got. Checking for updates gets the newest one."
    }

    // MARK: Nothing found

    @ViewBuilder private func nothingFound(_ report: PhasingOutReport) -> some View {
        if isNothingInstalled {
            EmptyState(
                symbol: "shippingbox", title: "Nothing installed yet",
                message: "When Homebrew drops something you installed with it, you can see that here.")
        } else if let unclear = report.unclearText {
            EmptyState(
                symbol: "questionmark", title: "Not everything could be looked up",
                message: "\(unclear) Homebrew isn't retiring anything else you have.")
        } else {
            let count = installed.contents?.items.count ?? 0
            EmptyState(
                symbol: "checkmark.circle",
                title: count == 1 ? "It is still looked after" : "All \(count.formatted()) are still looked after",
                message: "Homebrew isn't retiring anything you have, and still offers all of it. If that changes, it shows up "
                    + "here and on the page of the item.")
        }
    }

    // MARK: The list

    private func table(_ report: PhasingOutReport) -> some View {
        let entries = (report.unavailable + report.phasingOut).compactMap { report.entry($0.id) }
        return CatalogTable(
            sections: [.init(blocks: entries.map(card) + [TableBlock("about") { about(report) }])],
            purpose: .installed,
            changes: changes,
            selection: .constant(nil),
            label: "Phasing out",
            open: list.open
        )
        .listInPage()
        .padding(.top, 14)
    }

    private func card(_ entry: PhasingOutReport.Entry) -> TableBlock {
        let item = entry.installed.item
        return TableBlock("\(item.kind) \(item.token)") {
            let notice = NoticeWording(item, isGone: entry.isGone)
            let replacement = openPage?.replacement(notice?.replacement, for: item.id, changes)
            ItemCard(
                item: item, line: [item.kind.title, item.summary].compactMap(\.self).joined(separator: " · "),
                version: entry.installed.friendlyVersion, open: list.open
            ) {
                if let activity = changes.activity(of: item.id) {
                    BusyMark(activity: activity).look(.status)
                } else {
                    HStack(spacing: 12) {
                        if entry.installed.isHeld { StatusLabel.held }
                        StatusLabel(entry.stage)
                    }
                }
            } message: {
                Text(notice?.dates.last ?? "\(notice?.title ?? entry.stage.title).").fontWeight(.semibold)
                Text([
                    notice?.reason, entry.explanation, replacement?.text ?? notice?.replacementText,
                    entry.advice(hasReplacement: replacement?.isWorthTrying ?? false),
                ].compactMap(\.self).joined(separator: " "))
                    .foregroundStyle(Look.secondText)
            } buttons: {
                if entry.neededBy.isEmpty, changes.uninstaller.state(of: item.id) == .available {
                    UninstallButton(item: item, uninstaller: changes.uninstaller, title: "Uninstall…")
                }
                if let replacement, case .listed = replacement.listing {
                    Button("See \(replacement.name)") { list.open(replacement.id) }
                        .buttonStyle(.look(.main, .sheet))
                        .help("Open the page about \(replacement.name) in Browse")
                }
            }
            .padding(.bottom, 12)
        }
    }

    private func about(_ report: PhasingOutReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("What the two words mean")
            Tiles(minWidth: 260) {
                meaning(of: .phasingOut)
                meaning(of: .unavailable)
            }
            VStack(alignment: .leading, spacing: 6) {
                if let unclear = report.unclearText { Text(unclear) }
                Text("\(howRecent) Nothing here is removed unless you uninstall it.")
            }
            .look(.description)
            .foregroundStyle(Look.secondText)
            .lineSpacing(2)
            .textSelection(.enabled)
            .padding(.top, 6)
        }
        .padding(.top, 14)
        .padding(.bottom, 24)
    }

    private func meaning(of stage: PhasingOutStage) -> some View {
        Tile {
            Label(stage.title, systemImage: stage.symbol)
                .labelStyle(CloseLabel(space: 7))
                .look(.sectionTitle)
                .foregroundStyle(stage == .phasingOut ? Look.warning : Look.secondText)
            Text(stage.explanation).look(.description).foregroundStyle(Look.secondText).lineSpacing(2)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: When something is wrong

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
