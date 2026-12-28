import BrewskiCore
import SwiftUI

extension View {
    /// Shows the question whether to install something, whenever `installer` has one.
    /// - Parameter lookAlikes: Items that share their name with another. Those get Homebrew's own
    ///   name too, so nobody says yes to the wrong one.
    func installQuestion(_ changes: Changes, lookAlikes: Set<CatalogItem.ID>) -> some View {
        let installer = changes.installer
        return sheet(item: Binding(get: { installer.check }, set: { if $0 == nil { installer.cancel() } })) { check in
            InstallSheet(check: check, installer: installer, showsToken: lookAlikes.contains(check.item.id))
        }
    }
}

private struct InstallSheet: View {
    let check: InstallCheck
    let installer: Installer
    let showsToken: Bool

    private var item: CatalogItem { check.item }

    /// What is there already and would be taken over. Then it is another question.
    private var existing: [ExistingApp] {
        if case .plan(let plan, _) = check.answer { plan.existing } else { [] }
    }

    var body: some View {
        ConfirmationSheet(title: title, action: action, cancel: installer.cancel) {
            VStack(alignment: .leading, spacing: 12) { content }
        }
        .onChange(of: check.answer == nil) { _, isLooking in
            if !isLooking { AccessibilityNotification.Announcement(announcement).post() }
        }
    }

    private var copyTitle: String { "Install \(item.displayName)" }

    private var title: String {
        switch check.answer {
        case .plan where !existing.isEmpty: "Let Homebrew look after \(item.displayName)?"
        case nil, .plan, .unclear: "Install \(item.displayName)?"
        case .nothingToInstall: "There is nothing to install"
        case .failed: "\(item.displayName) can't be installed right now"
        }
    }

    private var action: ConfirmationAction {
        switch check.answer {
        case nil: .confirm("Install", nil)
        case .plan where !existing.isEmpty: .confirmDeliberately("Take Over", installer.confirm)
        case .plan, .unclear: .confirm("Install", installer.confirm)
        case .nothingToInstall, .failed: .tryAgain(installer.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Looking up what comes along…")
            }
            SlowNote(advice: "You can wait, or cancel.")
        case .plan(let plan, let remarks):
            facts(version: plan.version, download: plan.downloadText)
            notice
            ForEach(plan.takeOverTexts(for: item.displayName), id: \.self) { paragraph($0) }
            ForEach(plan.consequences(for: item.displayName), id: \.self) { paragraph($0) }
            if !plan.extras.isEmpty || !plan.updates.isEmpty {
                PartList(sections: sections(of: plan))
            }
            if let problem = remarks.problem {
                paragraph("\(problem.explanation) Installing will probably not work now.")
            }
            if !remarks.warnings.isEmpty {
                paragraph("Homebrew also says:")
                HomebrewWords(title: copyTitle, words: remarks.warnings)
            }
        case .unclear(let words):
            facts()
            notice
            paragraph("Brewski couldn't make out what comes along. Read what Homebrew says before you decide:")
            HomebrewWords(title: copyTitle, words: words)
        case .nothingToInstall(let words):
            paragraph("Homebrew found nothing to do for \(item.displayName). It is probably on this Mac already.")
            if !words.isEmpty { WordsOnDemand(title: copyTitle, words: words) }
        case .failed(let report, let words):
            paragraph(report.message)
            if let advice = report.advice { paragraph(advice) }
            RemedyButton(remedy: report.remedy, close: installer.cancel) { [installer, item] in
                installer.ask(about: item)
            }
            paragraph("Nothing was changed.").foregroundStyle(.secondary)
            WordsOnDemand(title: copyTitle, report: report, words: words)
        }
    }

    private func facts(version: String? = nil, download: String? = nil) -> some View {
        Text([item.kind.title, showsToken ? item.token : nil, version ?? item.friendlyVersion, download]
            .compactMap(\.self).joined(separator: " · "))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var notice: some View {
        if let notice = NoticeWording(item) { NoticeBanner(notice: notice) }
    }

    private func sections(of plan: InstallPlan) -> [PartList.Section] {
        [
            PartList.Section(title: "Extras that come along", parts: plan.extras),
            PartList.Section(title: "Already here, gets a newer version", parts: plan.updates),
        ].filter { !$0.rows.isEmpty }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true)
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
