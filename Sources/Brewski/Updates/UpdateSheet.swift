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
        ConfirmationSheet(mark: mark, title: title, subtitle: subtitle, note: note, action: action, cancel: updater.cancel) {
            VStack(alignment: .leading, spacing: 14) { content }
        }
        .onChange(of: check.answer == nil) { _, isLooking in
            if !isLooking { AccessibilityNotification.Announcement(announcement).post() }
        }
    }

    private var copyTitle: String { "Update \(name ?? "everything")" }
    private let symbol = "arrow.triangle.2.circlepath"

    private var mark: SheetMark {
        switch check.answer {
        case .failed(let report, _) where report.needsAdministrator:
            single.map { SheetMark($0.item, badge: "minus.circle") } ?? SheetMark(symbol: "minus.circle")
        case .failed, .unclear: .trouble
        case .nothingToUpdate, .plan, nil: single.map { SheetMark($0.item) } ?? SheetMark(symbol: symbol)
        }
    }

    private var title: String {
        switch check.answer {
        case nil:
            question(check.items.count)
        case .plan(let plan, _, _):
            question(plan.updates.count)
        case .nothingToUpdate:
            name.map { "\($0) is up to date" } ?? "Everything is up to date"
        case .failed(let report, _) where report.needsAdministrator:
            "\(name ?? "This") needs an administrator account"
        case .unclear, .failed:
            name.map { "\($0) can't be updated right now" } ?? "This can't be updated right now"
        }
    }

    private func question(_ count: Int) -> String {
        if let name { return "Update \(name)?" }
        return count == 1 ? "Update 1 item?" : "Update all \(count.formatted())?"
    }

    private var subtitle: Text? {
        switch check.answer {
        case nil: versions
        case .plan(let plan, _, _):
            single == nil
                ? Text("They are updated one after the other. You can stop in between.")
                : Text("\(versions ?? Text("")) \(plan.oldVersionsText(name))")
        case .nothingToUpdate: Text("Homebrew found nothing newer after all.")
        case .unclear: Text("Brewski couldn't make out what would change, so it won't update this. Nothing was changed.")
        case .failed(let report, _): report.needsAdministrator ? Text(report.message) : report.subtitle
        }
    }

    /// "From 25.2.1 to 25.3.0.", for a single one.
    private var versions: Text? {
        guard let single else { return nil }
        // From an unofficial source: the full name says which.
        let showsToken = lookAlikes.contains(single.id) || single.id.token.contains("/")
        let name = showsToken ? Text("\(Text(single.id.token).monospaced()): ") : Text("")
        let change = single.versions
        guard let old = change.old else { return Text("\(name)To \(Text(change.new).monospaced().fontWeight(.semibold).foregroundStyle(Look.text)).") }
        return Text("\(name)From \(Text(old).monospaced()) to \(Text(change.new).monospaced().fontWeight(.semibold).foregroundStyle(Look.text)).")
    }

    private var note: String? { check.answer?.plan?.downloadSize.map { "\($0) download." } }

    private var action: ConfirmationAction {
        let words = check.isAll ? "Update All" : "Update"
        return switch check.answer {
        case nil: .confirm(words, symbol: symbol, nil)
        case .plan(let plan, _, _):
            .confirm(
                words, symbol: symbol,
                openApps.notice(for: plan.appUses)?.mustQuitFirst == true ? nil : { updater.confirm() })
        case .failed(let report, _) where report.needsAdministrator: .close("OK")
        case .nothingToUpdate, .unclear, .failed: .tryAgain(updater.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            // Begins again with every item that is done, so many of them don't count as slow.
            SheetWait(text: lookingText).id(check.checkedCount)
        case .plan(let plan, let words, let warnings):
            OpenAppsWarning(uses: plan.appUses, openApps: openApps)
            PartList(sections: sections(of: plan))
            ForEach(plan.consequences(for: name, besideLists: true), id: \.self) { SheetLine(text: $0) }
            if let heldText = heldText(plan) { SheetLine(symbol: "pin", text: heldText) }
            if warnings.isEmpty {
                WordsOnDemand(title: copyTitle, words: words)
            } else {
                SheetWarnings(title: copyTitle, words: warnings)
            }
        case .nothingToUpdate(let words):
            WordsOnDemand(title: copyTitle, words: words)
        case .unclear(let words):
            HomebrewWords(title: copyTitle, words: words)
        case .failed(let report, _) where report.needsAdministrator:
            SheetNeedsAdministrator(report: report, outcome: "Nothing was updated.")
        case .failed(let report, let words):
            SheetTrouble(title: copyTitle, report: report, words: words, close: updater.cancel) { [updater, check] in
                if check.isAll { updater.askAboutAll() } else { check.items.first.map { updater.ask(about: $0.id) } }
            }
        }
    }

    /// What isn't updated because someone holds it, when it is about everything else.
    private func heldText(_ plan: UpdatePlan) -> String? {
        guard check.isAll else { return nil }
        let named = Set(plan.held.map(\.name))
        let held = (changes.updates.items ?? []).filter { $0.isHeld && !named.contains($0.item.token) }
        return switch held.count {
        case 0: nil
        case 1: "\(held[0].item.displayName) stays at \(held[0].versions.old ?? "its version"), because you hold it there."
        case let count: "\(count) others stay at their version, because you hold them there."
        }
    }

    private var lookingText: String {
        if changes.updates.isChecking { return "Waiting until the check for updates is done…" }
        if let done = check.checkedCount { return "Looking at them one by one: \(done) of \(check.items.count) done…" }
        return "Finding out what changes…"
    }

    private func sections(of plan: UpdatePlan) -> [PartList.Section] {
        let what = name ?? "a newer version"
        return [
            PartList.Section(title: "What gets updated", rows: check.isAll ? plan.updates.map(updateRow) : []),
            PartList.Section(
                title: "Extras that come along", note: "\(what) needs \(plan.extras.count == 1 ? "it" : "them")", parts: plan.extras),
            PartList.Section(title: "Gets a newer version too", note: "\(name ?? "something else") needs that", parts: plan.needed),
            PartList.Section(title: "May be updated too", parts: plan.followers),
            PartList.Section(title: "Left as they are", note: "because you hold them there", parts: plan.held),
            PartList.Section(
                title: "Can't be updated now",
                rows: plan.unavailable.map {
                    PartList.Row(
                        symbol: $0.item.kind.symbol,
                        item: $0.item,
                        title: $0.item.displayName,
                        detail: $0.report.message,
                        help: $0.report.text
                    )
                }
            ),
        ].filter { !$0.rows.isEmpty }
    }

    /// Says so if it fixes a security problem, but only if that is certain.
    private func updateRow(_ part: ChangePart) -> PartList.Row {
        var row = PartList.Row(part)
        let security = changes.security
        if let item = part.item, let problem = security.report?.problem(of: item.id), !security.fixes(for: problem).isEmpty,
           security.fixes(for: problem).allSatisfy({ if case .available = $0 { true } else { false } }) {
            row.detail = "Fixes a security problem"
            row.isProblem = true
        }
        return row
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
