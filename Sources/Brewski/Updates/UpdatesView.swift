import BrewskiCore
import SwiftUI

/// For what there is a newer version. A row leads to the page of the item.
struct UpdatesView: View {
    let changes: Changes
    let catalog: CatalogStore
    let list: SectionList

    @Environment(\.troubleHelp) private var help
    @AppStorage("healthArea") private var healthArea = HealthArea.security

    private var updates: UpdateStore { changes.updates }
    private var updater: Updater { changes.updater }

    var body: some View {
        let groups = groups
        SectionPage(title: "Updates", subtitle: subtitle(groups)) {
            if groups?.isUpToDate != true { checkButton }
            if updater.progress?.isOver == false {
                Button("Stop", action: updater.stop)
                    .disabled(updater.progress?.isStopping == true)
                    .help("Stop this update, and don't start the ones that wait")
            } else if groups?.ready.isEmpty == false {
                Button("Update All", action: updater.askAboutAll)
                    .buttonStyle(.look(.main, .sheet))
                    .disabled(Connection.shared.isOffline)
                    .help("See what would change, and then update everything that isn't held")
            }
        } content: {
            if let groups, let installed = changes.installed.contents {
                VStack(alignment: .leading, spacing: 0) {
                    note.padding(.trailing, Look.Space.trailing).padding(.bottom, 14)
                    table(groups, installed)
                }
            } else if let problem = updates.readProblem ?? changes.installed.problem, !changes.installed.isRefreshing {
                TroubleView(
                    title: "Couldn't look for updates", trouble: problem, tryAgain: { changes.installed.startRefresh() })
            } else {
                WaitingView(title: "Looking for updates…")
            }
        }
        .onAppear(perform: changes.checkForUpdatesIfDue)
    }

    private func check() {
        updater.clearResults()
        updates.check()
    }

    private var checkButton: some View {
        Button("Check Now", systemImage: "arrow.clockwise", action: check)
            .disabled(!updates.canCheck)
            .help("Get the newest list of versions from Homebrew")
    }

    // MARK: What there is

    private struct Groups {
        var failed: [UpdateResult] = []
        var underWay: [CatalogItem] = []
        var ready: [CatalogItem] = []
        var done: [CatalogItem] = []
        var held: [CatalogItem] = []
        var unapproved: [CatalogItem] = []
        var workingCount = 0

        var isUpToDate: Bool { failed.isEmpty && underWay.isEmpty && ready.isEmpty && done.isEmpty }
    }

    private var groups: Groups? {
        guard let items = updates.items, let installed = changes.installed.contents else { return nil }
        var groups = Groups()
        groups.failed = updater.failures.filter { changes.activity(of: $0.id) == nil }
        let failed = Set(groups.failed.map(\.id))
        var working: [CatalogItem] = [], waiting: [CatalogItem] = []
        for item in items where !failed.contains(item.id) {
            switch changes.activity(of: item.id) {
            case .waiting: waiting.append(item.item)
            case .some: working.append(item.item)
            case nil where item.isHeld: groups.held.append(item.item)
            case nil: groups.ready.append(item.item)
            }
        }
        // What closes a serious hole goes first.
        let urgent = Set(changes.security.report?.problems.filter { $0.worst >= .high }.map(\.id) ?? [])
        groups.ready = groups.ready.filter { urgent.contains($0.id) } + groups.ready.filter { !urgent.contains($0.id) }
        groups.underWay = working + waiting
        groups.workingCount = working.count
        let listed = Set(items.map(\.id)).union(failed)
        // Something even newer may have turned up since: then it is in the list above.
        groups.done = updater.results.filter { $0.isUpdated && !listed.contains($0.id) }.map(\.item)
        // Homebrew says nothing about these, which would look as if they are up to date. Just after an approval
        // was withdrawn, something can still be in both.
        groups.unapproved = installed.unapproved
            .filter { !listed.contains($0.id) && updater.result(of: $0.id) == nil }.map(\.item)
        return groups
    }

    private func subtitle(_ groups: Groups?) -> String {
        let checked = updates.isChecking ? "Checking for updates…"
            : updates.lastChecked.map { "Last checked \($0.inWords)" } ?? "Not checked by Brewski yet"
        guard let groups else { return checked }
        func count(_ number: Int, _ words: String) -> String? { number > 0 ? "\(number.formatted()) \(words)" : nil }
        let ready = count(groups.ready.count, "ready")
        let state = if !groups.underWay.isEmpty {
            [
                updater.progress?.isStopping == true ? "Stopping…" : count(groups.workingCount, "updating now"),
                count(groups.underWay.count - groups.workingCount, "waiting"), ready,
            ].compactMap(\.self).joined(separator: ", ")
        } else if let progress = updater.progress {
            [progress.text, progress.isOver ? ready : nil].compactMap(\.self).joined(separator: ", ")
        } else {
            ready ?? "Nothing to update"
        }
        return "\(state) · \(checked)"
    }

    // MARK: The list

    private func table(_ groups: Groups, _ installed: InstalledContents) -> some View {
        let sections = sections(groups, installed)
        return CatalogTable(
            sections: sections,
            lookAlikes: catalog.lookAlikes.union(installed.lookAlikes),
            installed: installed,
            purpose: .updates,
            changes: changes,
            selection: list.selection,
            takesFocus: list.takesFocus,
            label: "Updates",
            open: list.open
        )
        .listInPage()
        .chosenItem(list.chosen(in: sections))
    }

    private func sections(_ groups: Groups, _ installed: InstalledContents) -> [CatalogTable.Section] {
        func section(_ title: String, _ items: [CatalogItem], _ note: String? = nil) -> CatalogTable.Section {
            .init(title: title, note: [items.count.formatted(), note].compactMap(\.self).joined(separator: " · "), items: items)
        }
        var sections: [CatalogTable.Section] = []
        if groups.isUpToDate { sections.append(.init(blocks: [upToDate(groups)])) }
        sections += [
            .init(title: "Didn't work", note: groups.failed.count.formatted(), blocks: groups.failed.map(failure)),
            section("Under way", groups.underWay),
            section("Ready", groups.ready),
            section("Just updated", groups.done),
            section("Held at their version", groups.held, "updates leave these alone"),
            section("Not checked", groups.unapproved, "their source isn't approved"),
        ].filter { !$0.items.isEmpty || !$0.blocks.isEmpty }
        if !groups.ready.isEmpty, changes.security.lastScanned == nil { sections.append(.init(blocks: [severityUnknown])) }
        if let text = installed.selfUpdatingText(areIncluded: updates.includesSelfUpdating) {
            sections.append(.init(blocks: [selfUpdating(text)]))
        }
        return sections
    }

    private func upToDate(_ groups: Groups) -> TableBlock {
        TableBlock("up to date") {
            if let date = updates.lastChecked {
                StateCard(
                    tone: .good, symbol: "checkmark",
                    title: groups.unapproved.isEmpty ? "Everything is up to date" : "Everything that was checked is up to date",
                    message: "Brewski asked Homebrew \(date.inWords). Nothing newer is waiting."
                ) { checkButton }
            } else {
                StateCard(
                    tone: .unknown, symbol: "arrow.triangle.2.circlepath", title: "No updates found yet",
                    message: "Check for updates to get the newest list of versions."
                ) { checkButton.buttonStyle(.look(.main, .sheet)) }
            }
        }
    }

    private func failure(_ result: UpdateResult) -> TableBlock {
        TableBlock("failed \(result.item.kind) \(result.item.token)") {
            let version = updates.item(result.id)?.versionText ?? result.versionText
            ItemCard(
                item: result.item, line: result.item.kind.title, version: version, isBad: true, open: list.open
            ) {
                StatusLabel(title: "Didn't work", symbol: "exclamationmark.octagon", tone: .bad)
            } message: {
                Text(result.report.message).fontWeight(.semibold)
                if let advice = result.report.advice { Text(advice).foregroundStyle(Look.secondText) }
            } buttons: {
                RemedyButton(remedy: result.report.remedy)
                WordsButton(title: "Update \(result.item.displayName)", report: result.report, words: result.words)
                if updater.state(of: result.id) == .available {
                    UpdateButton(item: result.item, updater: updater, isAgain: true)
                        .buttonStyle(.look(.main, .sheet))
                        .disabled(Connection.shared.isOffline)
                }
            }
            .padding(.bottom, 10)
        }
    }

    /// Only the person may start that check, so this leads to where it says what it sends.
    private var severityUnknown: TableBlock {
        TableBlock("severity unknown") {
            NoteBox(tone: .plain, symbol: "shield") {
                HStack(spacing: 14) {
                    Text("Which of these fix a security problem, and how bad it is, isn't known yet. The security check can tell for command-line tools.")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Go to Security") {
                        healthArea = .security
                        help?.navigation.show(.health)
                    }
                    .buttonStyle(.look())
                }
            }
            .padding(.top, 22)
        }
    }

    private func selfUpdating(_ text: String) -> TableBlock {
        TableBlock("self-updating") {
            Toggle(isOn: Binding(get: { updates.includesSelfUpdating }, set: { updates.includesSelfUpdating = $0 })) {
                HStack(spacing: 14) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Look.secondText)
                        .frame(width: 36, height: 36)
                        .background(Look.strongFill, in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Include apps that update themselves").look(.sectionTitle)
                        Text(text).look(.description).foregroundStyle(Look.secondText).lineSpacing(2)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .toggleStyle(.look)
            .disabled(updater.progress?.isOver == false)
            .card(padding: 14)
            .padding(.top, 22)
            .padding(.bottom, 20)
        }
    }

    // MARK: When something is wrong

    @ViewBuilder private var note: some View {
        if let problem = updates.checkProblem {
            TroubleNote(
                consequence: "Couldn't check for updates. This list may be out of date.",
                title: "Check for updates", trouble: problem, isBusy: !updates.canCheck, tryAgain: check)
        } else if let problem = updates.readProblem ?? changes.installed.problem {
            TroubleNote(
                consequence: "Couldn't look at what is out of date just now. This list may not be right.",
                title: "Look at what is out of date", trouble: problem, isBusy: changes.installed.isRefreshing,
                tryAgain: { changes.installed.startRefresh() })
        }
    }
}
