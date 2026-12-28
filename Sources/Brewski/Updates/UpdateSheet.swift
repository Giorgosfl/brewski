import BrewskiCore
import SwiftUI

extension View {
    /// Shows the question whether to update something, whenever `updater` has one.
    /// - Parameter lookAlikes: Items that share their name with another. Those get Homebrew's own
    ///   name too, so nobody says yes to the wrong one.
    func updateQuestion(_ changes: Changes, lookAlikes: Set<CatalogItem.ID>) -> some View {
        let updater = changes.updater
        return sheet(item: Binding(get: { updater.check }, set: { if $0 == nil { updater.cancel() } })) { check in
            UpdateSheet(check: check, updater: updater, changes: changes, lookAlikes: lookAlikes)
        }
    }
}

private struct UpdateSheet: View {
    let check: UpdateCheck
    let updater: Updater
    let changes: Changes
    let lookAlikes: Set<CatalogItem.ID>

    private var openApps: OpenApps { changes.openApps }

    /// `nil` when it is about all of them.
    private var single: OutdatedItem? { check.isAll ? nil : check.items.first }
    private var name: String? { single?.item.displayName }

    var body: some View {
        ConfirmationSheet(title: title, action: action, cancel: updater.cancel) {
            VStack(alignment: .leading, spacing: 12) { content }
        }
        .onChange(of: check.answer == nil) { _, isLooking in
            if !isLooking { AccessibilityNotification.Announcement(announcement).post() }
        }
    }

    private var copyTitle: String { "Update \(name ?? "everything")" }

    private var title: String {
        switch check.answer {
        case nil:
            question(check.items.count)
        case .plan(let plan, _, _):
            question(plan.updates.count)
        case .nothingToUpdate:
            name.map { "\($0) is up to date" } ?? "Everything is up to date"
        case .unclear, .failed:
            name.map { "\($0) can't be updated right now" } ?? "This can't be updated right now"
        }
    }

    private func question(_ count: Int) -> String {
        if let name { return "Update \(name)?" }
        return count == 1 ? "Update 1 item?" : "Update \(count) items?"
    }

    private var action: ConfirmationAction {
        switch check.answer {
        case nil: .confirm(check.isAll ? "Update All" : "Update", nil)
        case .plan(let plan, _, _):
            .confirm(
                check.isAll ? "Update All" : "Update",
                openApps.notice(for: plan.appUses)?.mustQuitFirst == true ? nil : { updater.confirm() })
        case .nothingToUpdate, .unclear, .failed: .tryAgain(updater.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(lookingText)
            }
            // Begins again with every item that is done, so many of them don't count as slow.
            SlowNote(advice: "You can wait, or cancel.").id(check.checkedCount)
        case .plan(let plan, let words, let warnings):
            if let single { facts(single, download: plan.downloadSize) }
            OpenAppsWarning(uses: plan.appUses, openApps: openApps)
            ForEach(plan.consequences(for: name), id: \.self) { paragraph($0) }
            let sections = sections(of: plan)
            if !sections.isEmpty { PartList(sections: sections) }
            if warnings.isEmpty {
                WordsOnDemand(title: copyTitle, words: words)
            } else {
                paragraph("Homebrew also says:")
                HomebrewWords(title: copyTitle, words: warnings)
            }
        case .nothingToUpdate(let words):
            paragraph("Homebrew found nothing newer after all.")
            WordsOnDemand(title: copyTitle, words: words)
        case .unclear(let words):
            paragraph("Brewski couldn't make out what would change, so it won't update this. Homebrew says:")
            HomebrewWords(title: copyTitle, words: words)
            nothingChanged
        case .failed(let report, let words):
            paragraph(report.message)
            if let advice = report.advice { paragraph(advice) }
            RemedyButton(remedy: report.remedy, close: updater.cancel) { [updater, check] in
                if check.isAll { updater.askAboutAll() } else { check.items.first.map { updater.ask(about: $0.id) } }
            }
            nothingChanged
            WordsOnDemand(title: copyTitle, report: report, words: words)
        }
    }

    private var lookingText: String {
        if changes.updates.isChecking { return "Waiting until the check for updates is done…" }
        if let done = check.checkedCount { return "Looking at them one by one: \(done) of \(check.items.count) done…" }
        return "Finding out what changes…"
    }

    private func facts(_ update: OutdatedItem, download: String?) -> some View {
        // From an unofficial source: the full name says which.
        let showsToken = lookAlikes.contains(update.id) || update.id.token.contains("/")
        return Text([update.item.kind.title, showsToken ? update.id.token : nil, update.versionText, download]
            .compactMap(\.self).joined(separator: " · "))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func sections(of plan: UpdatePlan) -> [PartList.Section] {
        [
            PartList.Section(title: "Gets a newer version", parts: check.isAll ? plan.updates : []),
            PartList.Section(title: "Extras that come along", parts: plan.extras),
            PartList.Section(title: "Already here, gets a newer version too", parts: plan.needed),
            PartList.Section(title: "May be updated too", parts: plan.followers),
            PartList.Section(title: "Held, stays as it is", parts: plan.held),
            PartList.Section(
                title: "Can't be updated now",
                rows: plan.unavailable.map {
                    PartList.Row(
                        symbol: $0.item.kind.symbol,
                        title: $0.item.displayName,
                        detail: $0.report.message,
                        help: $0.report.text
                    )
                }
            ),
        ].filter { !$0.rows.isEmpty }
    }

    private var nothingChanged: some View {
        paragraph("Nothing was changed.").foregroundStyle(.secondary)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true)
    }

    private var announcement: String {
        switch check.answer {
        case .plan(let plan, _, _):
            ([title] + (openApps.notice(for: plan.appUses)?.texts ?? []) + plan.consequences(for: name)).joined(separator: " ")
        case .failed(let report, _): report.message
        case .nothingToUpdate, .unclear, nil: title
        }
    }
}
