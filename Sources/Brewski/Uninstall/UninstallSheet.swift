import BrewskiCore
import SwiftUI

extension View {
    /// Shows the question whether to uninstall something, whenever `uninstaller` has one.
    /// - Parameter lookAlikes: Items that share their name with another. Those get Homebrew's own
    ///   name too, so nobody says yes to the wrong one.
    func uninstallQuestion(_ changes: Changes, lookAlikes: Set<CatalogItem.ID>) -> some View {
        let uninstaller = changes.uninstaller
        return sheet(item: Binding(get: { uninstaller.check }, set: { if $0 == nil { uninstaller.cancel() } })) { check in
            UninstallSheet(
                check: check,
                uninstaller: uninstaller,
                openApps: changes.openApps,
                // From an unofficial source: the full name says which.
                showsToken: lookAlikes.contains(check.item.id) || check.item.id.token.contains("/")
            )
        }
    }
}

private struct UninstallSheet: View {
    let check: UninstallCheck
    let uninstaller: Uninstaller
    let openApps: OpenApps
    let showsToken: Bool

    private var item: CatalogItem { check.item.item }

    var body: some View {
        ConfirmationSheet(title: title, action: action, cancel: uninstaller.cancel) {
            VStack(alignment: .leading, spacing: 12) { content }
        }
        .onChange(of: check.answer == nil) { _, isLooking in
            if !isLooking { AccessibilityNotification.Announcement(announcement).post() }
        }
    }

    private var copyTitle: String { "Uninstall \(item.displayName)" }

    private var title: String {
        switch check.answer {
        case nil, .plan: "Uninstall \(item.displayName)?"
        case .needed: "\(item.displayName) is still needed"
        case .unclear, .failed: "\(item.displayName) can't be uninstalled right now"
        }
    }

    private var action: ConfirmationAction {
        switch check.answer {
        case nil: .confirmRemoval("Uninstall", nil)
        case .plan(let plan, _, _):
            .confirmRemoval(
                check.deletesData ? "Uninstall and Delete Data" : "Uninstall",
                openApps.notice(for: plan.appUses(of: item.displayName))?.mustQuitFirst == true ? nil : { uninstaller.confirm() })
        case .needed, .unclear, .failed: .tryAgain(uninstaller.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Finding out what goes…")
            }
            SlowNote(advice: "You can wait, or cancel.")
        case .plan(let plan, let words, let warnings):
            facts(version: plan.version)
            OpenAppsWarning(uses: plan.appUses(of: item.displayName), openApps: openApps)
            ForEach(plan.consequences(for: item.displayName, deletingData: check.deletesData), id: \.self) { paragraph($0) }
            let sections = sections(of: plan)
            if !sections.isEmpty {
                // Only extras: the sentence above already says that they go too.
                if sections.map(\.title) != [extrasTitle] { paragraph("This goes:") }
                PartList(sections: sections)
            }
            if plan.canDeleteData { dataChoice }
            if warnings.isEmpty {
                if plan.contents == .tool { WordsOnDemand(title: copyTitle, words: words) }
            } else {
                paragraph("Homebrew also says:")
                HomebrewWords(title: copyTitle, words: warnings)
            }
        case .needed(let parts, let words):
            paragraph(parts.count == 1
                ? "This needs it, so it has to stay. Uninstall this first if you don't use it any more."
                : "These \(parts.count) need it, so it has to stay. Uninstall them first if you don't use them any more.")
            PartList(sections: [PartList.Section(title: "Needed by", parts: parts)])
            if parts.count == 1 { RemedyButton(remedy: .uninstall(parts[0].name, parts[0].kind), close: uninstaller.cancel) }
            nothingChanged
            WordsOnDemand(title: copyTitle, words: words)
        case .unclear(let words):
            paragraph("Brewski couldn't make out what would go, so it won't uninstall this. Homebrew says:")
            HomebrewWords(title: copyTitle, words: words)
            nothingChanged
        case .failed(let report, let words):
            paragraph(report.message)
            if let advice = report.advice { paragraph(advice) }
            RemedyButton(remedy: report.remedy, close: uninstaller.cancel)
            nothingChanged
            WordsOnDemand(title: copyTitle, report: report, words: words)
        }
    }

    private func facts(version: String?) -> some View {
        let version = version == "latest" ? nil : version
        return Text([item.kind.title, showsToken ? item.token : nil, version].compactMap(\.self).joined(separator: " · "))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var dataChoice: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(
                "Also delete its settings and data",
                isOn: Binding(get: { check.deletesData }, set: uninstaller.setDeletesData)
            )
            .toggleStyle(.checkbox)
            Text("This can also remove files that other apps use.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.leading, 20)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private let extrasTitle = "Extras that go too"

    private func sections(of plan: UninstallPlan) -> [PartList.Section] {
        let parts = (plan.record?.parts ?? []).map {
            PartList.Row(symbol: $0.type == "app" ? "macwindow" : "doc", title: $0.name, detail: $0.detail)
        }
        return [
            PartList.Section(title: "The app", rows: parts + (plan.record?.steps ?? []).map(PartList.Row.init)),
            PartList.Section(title: extrasTitle, parts: plan.extras),
            PartList.Section(
                title: "Settings and data, as far as they are there",
                rows: check.deletesData ? (plan.record?.dataSteps ?? []).map(PartList.Row.init) : []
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
            ([title] + (openApps.notice(for: plan.appUses(of: item.displayName))?.texts ?? [])
                + plan.consequences(for: item.displayName, deletingData: check.deletesData)).joined(separator: " ")
        case .needed(let parts, _): "\(title) by \(parts.map(\.displayName).joined(separator: ", "))."
        case .failed(let report, _): report.message
        case .unclear, nil: title
        }
    }
}

extension PartList.Row {
    fileprivate init(_ step: RemovalStep) {
        let symbol = switch step.action {
        case .trash, .delete, .deleteEmptyFolder, .deletePackage: "trash"
        case .stopService, .closeApp, .removeLoginItem, .removeSystemExtension: "xmark.circle"
        case .runScript, .runSteps, .other: "questionmark.circle"
        }
        self.init(symbol: symbol, title: step.title, detail: step.detail, help: step.target)
    }
}
