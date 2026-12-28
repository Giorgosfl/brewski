import BrewskiCore
import SwiftUI

extension View {
    /// Shows the question whether to install something, whenever `installer` has one.
    /// - Parameter lookAlikes: Items that share their name with another. Those get Homebrew's own
    ///   name too, so nobody says yes to the wrong one.
    func installQuestion(_ changes: Changes, lookAlikes: Set<CatalogItem.ID>) -> some View {
        let installer = changes.installer
        return sheet(item: Binding(get: { installer.check }, set: { if $0 == nil { installer.cancel() } })) { check in
            InstallSheet(check: check, changes: changes, showsToken: lookAlikes.contains(check.item.id))
        }
    }
}

private struct InstallSheet: View {
    let check: InstallCheck
    let changes: Changes
    let showsToken: Bool
    @Environment(\.troubleHelp) private var help

    private var installer: Installer { changes.installer }

    private var item: CatalogItem { check.item }

    /// What is there already and would be taken over. Then it is another question.
    private var existing: [ExistingApp] {
        if case .plan(let plan, _) = check.answer { plan.existing } else { [] }
    }

    var body: some View {
        ConfirmationSheet(mark: mark, title: title, subtitle: subtitle, note: note, action: action, cancel: installer.cancel) {
            VStack(alignment: .leading, spacing: 14) { content }
        }
        .onChange(of: check.answer == nil) { _, isLooking in
            if !isLooking { AccessibilityNotification.Announcement(announcement).post() }
        }
    }

    private var copyTitle: String { "Install \(item.displayName)" }

    private var mark: SheetMark {
        if case .failed(let report, _) = check.answer {
            return report.needsAdministrator ? SheetMark(item, badge: "minus.circle") : .trouble
        }
        return SheetMark(item)
    }

    private var title: String {
        switch check.answer {
        case .plan where !existing.isEmpty:
            existing.count > 1 ? "Some of this is already on this Mac"
                : "\(existing[0].displayName) is already \(existing[0].path.hasPrefix("/Applications/") ? "in Applications" : "on this Mac")"
        case nil, .plan, .unclear: "Install \(item.displayName)?"
        case .nothingToInstall: "There is nothing to install"
        case .failed(let report, _):
            report.needsAdministrator
                ? "\(item.displayName) needs an administrator account" : "\(item.displayName) can't be installed right now"
        }
    }

    private var subtitle: Text? {
        switch check.answer {
        case .plan(let plan, _) where !existing.isEmpty:
            Text("\(plan.takeOverTexts(for: item.displayName)[0]) Nothing has been changed.")
        case .plan(let plan, _):
            Text("\(item.introduction(version: plan.version ?? item.friendlyVersion, showsToken: showsToken)) Nothing has been changed yet.")
        case nil, .unclear:
            Text("\(item.introduction(version: item.friendlyVersion, showsToken: showsToken)) Nothing has been changed yet.")
        case .nothingToInstall:
            Text("Homebrew found nothing to do for \(item.displayName). It is probably on this Mac already.")
        case .failed(let report, _): report.needsAdministrator ? Text(report.message) : report.subtitle
        }
    }

    private var note: String? {
        guard case .plan(let plan, _) = check.answer, existing.isEmpty else { return nil }
        return plan.downloadText.map { "\($0)." } ?? "Homebrew doesn't say how big the download is."
    }

    private var action: ConfirmationAction {
        switch check.answer {
        case nil: .confirm("Install", symbol: "arrow.down.to.line", nil)
        case .plan where !existing.isEmpty:
            .confirmDeliberately(
                "Let Brewski Look After \(existing.count == 1 ? "It" : "Them")",
                refusal: "Leave \(existing.count == 1 ? "It" : "Them") Alone", installer.confirm)
        case .plan, .unclear: .confirm("Install", symbol: "arrow.down.to.line", installer.confirm)
        case .failed(let report, _) where report.needsAdministrator: .close("OK")
        case .nothingToInstall, .failed: .tryAgain(installer.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            SheetWait(text: "Looking up what comes along…")
        case .plan(let plan, let remarks):
            notice
            takeOver(plan)
            PartList(sections: sections(of: plan))
            if !present(plan).isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    SheetLabel(title: "Already on this Mac", note: "\(present(plan).count.formatted()) · used as \(present(plan).count == 1 ? "it is" : "they are")")
                    ItemChips(items: present(plan))
                }
            }
            ForEach(plan.consequences(for: item.displayName, besideLists: true), id: \.self) { SheetLine(text: $0) }
            if existing.isEmpty, item.kind == .commandLineTool { place }
            if let problem = remarks.problem {
                NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                    Text("\(problem.explanation) Installing will probably not work now.").fixedSize(horizontal: false, vertical: true)
                }
            }
            if !remarks.warnings.isEmpty { SheetWarnings(title: copyTitle, words: remarks.warnings) }
        case .unclear(let words):
            notice
            SheetLine(text: "Brewski couldn't make out what comes along. Read what Homebrew says before you decide:")
            HomebrewWords(title: copyTitle, words: words)
        case .nothingToInstall(let words):
            if !words.isEmpty { WordsOnDemand(title: copyTitle, words: words) }
        case .failed(let report, _) where report.needsAdministrator:
            SheetNeedsAdministrator(report: report, outcome: "Nothing was installed.")
        case .failed(let report, let words):
            SheetTrouble(title: copyTitle, report: report, words: words, close: installer.cancel) { [installer, item] in
                installer.ask(about: item)
            }
        }
    }

    /// What the two buttons mean, when something is there already.
    @ViewBuilder private func takeOver(_ plan: InstallPlan) -> some View {
        let texts = plan.takeOverTexts(for: item.displayName)
        if let first = existing.first, texts.count > 1 {
            let isOne = existing.count == 1
            VStack(spacing: 8) {
                SheetBox(symbol: "checkmark", lead: "Let Brewski look after \(isOne ? "it" : "them").", text: texts[1])
                SheetBox(
                    symbol: "minus.circle", lead: "Leave \(isOne ? "it" : "them") alone.",
                    text: isOne ? "Nothing is installed, and \(first.displayName) stays exactly as it is."
                        : "Nothing is installed, and they stay exactly as they are.")
            }
            ForEach(texts.dropFirst(2), id: \.self) { SheetLine(text: $0) }
        }
    }

    private var place: some View {
        // The folder of Homebrew's own is one above the one with its command.
        let folder = help?.homebrew.runner?.executable.deletingLastPathComponent().deletingLastPathComponent().path
            ?? HomebrewCatalog.standardHomebrewFolder
        return VStack(alignment: .leading, spacing: 6) {
            SheetLabel(title: "Where it goes")
            Text("Into Homebrew's own folder, \(Text(folder).monospaced().foregroundStyle(Look.text)). Nothing is added to Applications, and you can uninstall it here later.")
                .look(.body)
                .lineSpacing(2)
                .foregroundStyle(Look.secondText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var notice: some View {
        if let notice = NoticeWording(item) { NoticeBanner(notice: notice) }
    }

    private func sections(of plan: InstallPlan) -> [PartList.Section] {
        [
            PartList.Section(
                title: "Extras that come along", note: "\(item.displayName) needs \(plan.extras.count == 1 ? "it" : "them") to work",
                parts: plan.extras),
            PartList.Section(title: "Already here, gets a newer version", parts: plan.updates),
        ].filter { !$0.rows.isEmpty }
    }

    /// What it needs and is there already.
    private func present(_ plan: InstallPlan) -> [CatalogItem] {
        guard let installed = changes.installed.contents else { return [] }
        let changing = Set((plan.extras + plan.updates).map(\.name))
        return item.dependencies.compactMap { need in
            changing.contains(need.token) ? nil : installed.item(named: need.token, kind: need.kind)?.item
        }
    }

    private var announcement: String {
        switch check.answer {
        case .plan(let plan, _):
            (plan.takeOverTexts(for: item.displayName) + plan.consequences(for: item.displayName)).joined(separator: " ")
        case .unclear: "Brewski couldn't make out what comes along."
        case .failed(let report, _): report.message
        case .nothingToInstall, nil: title
        }
    }
}

extension ExistingApp {
    /// Its name as Finder shows it.
    fileprivate var displayName: String { name.hasSuffix(".app") ? String(name.dropLast(4)) : name }
}
