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
        ConfirmationSheet(mark: mark, title: title, subtitle: subtitle, note: note, action: action, cancel: uninstaller.cancel) {
            VStack(alignment: .leading, spacing: 14) { content }
        }
        .onChange(of: check.answer == nil) { _, isLooking in
            if !isLooking { AccessibilityNotification.Announcement(announcement).post() }
        }
    }

    private var copyTitle: String { "Uninstall \(item.displayName)" }

    private var mark: SheetMark {
        switch check.answer {
        case nil, .plan: SheetMark(item)
        case .needed: SheetMark(item, badge: "link")
        case .unclear, .failed: .trouble
        }
    }

    private var title: String {
        switch check.answer {
        case nil, .plan: "Uninstall \(item.displayName)?"
        case .needed: "\(item.displayName) is still needed"
        case .unclear, .failed: "\(item.displayName) can't be uninstalled right now"
        }
    }

    private var subtitle: Text? {
        switch check.answer {
        case nil: item.introduction(version: check.item.version, showsToken: showsToken)
        case .plan(let plan, _, _): Text("\(going(plan))\(canComeBack ? " You can install it again here any time." : "")")
        case .needed(let parts, _):
            Text(parts.count == 1
                ? "This needs it, so it has to stay. Uninstall this first if you don't use it any more. Nothing was changed."
                : "These \(parts.count) need it, so it has to stay. Uninstall them first if you don't use them any more. Nothing was changed.")
        case .unclear: Text("Brewski couldn't make out what would go, so it won't uninstall this. Nothing was changed.")
        case .failed(let report, _): report.subtitle
        }
    }

    /// Not from an unofficial source: Brewski only installs what is in Homebrew's own list.
    private var canComeBack: Bool { !item.isDisabled && !item.token.contains("/") }

    private func going(_ plan: UninstallPlan) -> Text {
        let name = showsToken ? Text(" of \(Text(item.token).monospaced())") : Text("")
        guard let version = plan.version, version != "latest" else {
            return showsToken ? Text("\(Text(item.token).monospaced()) is removed from this Mac.") : Text("It is removed from this Mac.")
        }
        return Text("Version \(Text(CatalogItem.friendly(version)).monospaced())\(name) is removed from this Mac.")
    }

    private var note: String? {
        guard let extras = check.answer?.plan?.extras, !extras.isEmpty else { return nil }
        return "\(item.displayName) and the \(extras.count == 1 ? "extra" : "\(extras.count.formatted()) extras")"
    }

    private var action: ConfirmationAction {
        switch check.answer {
        case nil: .confirmRemoval("Uninstall", nil)
        case .plan(let plan, _, _):
            .confirmRemoval(
                check.deletesData ? "Uninstall and Delete Data"
                    : plan.extras.isEmpty ? "Uninstall" : "Uninstall \((plan.extras.count + 1).formatted())",
                openApps.notice(for: plan.appUses(of: item.displayName))?.mustQuitFirst == true ? nil : { uninstaller.confirm() })
        case .needed, .unclear, .failed: .tryAgain(uninstaller.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            SheetWait(text: "Finding out what goes…")
        case .plan(let plan, let words, let warnings):
            OpenAppsWarning(uses: plan.appUses(of: item.displayName), openApps: openApps)
            PartList(sections: sections(of: plan))
            ForEach(plan.consequences(for: item.displayName, deletingData: check.deletesData, besideLists: true), id: \.self) {
                SheetLine(text: $0)
            }
            if plan.canDeleteData { dataChoice(plan.record?.dataSteps ?? []) }
            if warnings.isEmpty {
                if plan.contents == .tool { WordsOnDemand(title: copyTitle, words: words) }
            } else {
                SheetWarnings(title: copyTitle, words: warnings)
            }
        case .needed(let parts, let words):
            PartList(sections: [PartList.Section(title: "Needed by", parts: parts)])
            if parts.count == 1 { RemedyButton(remedy: .uninstall(parts[0].name, parts[0].kind), close: uninstaller.cancel) }
            WordsOnDemand(title: copyTitle, words: words)
        case .unclear(let words):
            HomebrewWords(title: copyTitle, words: words)
        case .failed(let report, let words):
            SheetTrouble(title: copyTitle, report: report, words: words, close: uninstaller.cancel)
        }
    }

    /// Off until someone ticks it. What it is about is there to read either way.
    private func dataChoice(_ steps: [RemovalStep]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { check.deletesData }, set: uninstaller.setDeletesData)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Also remove its settings and data").font(.system(size: 13.5, weight: .bold))
                    Text(dataText(steps))
                        .look(.description)
                        .foregroundStyle(Look.secondText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(SheetCheckbox())
            VStack(alignment: .leading, spacing: 8) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(steps, id: \.self) { step in
                            Text(step.isPath ? step.target : "\(step.title): \(step.detail)")
                                .look(.output)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(height: 19)
                                .help("\(step.target)\n\(step.detail)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .foregroundStyle(Look.secondText)
                .frame(height: min(CGFloat(steps.count), 6.5) * 19 + 16)
                .outputBox()
                Text(check.deletesData ? "All of this goes, as far as it is there." : "Left unticked, all of this stays where it is.")
                    .look(.description)
                    .foregroundStyle(Look.secondText)
            }
            .padding(.leading, 28)
        }
    }

    private func dataText(_ steps: [RemovalStep]) -> String {
        let isForGood = steps.contains { $0.action != .trash }
        return "What \(item.displayName) saved on this Mac. This can also remove files that other apps use. "
            + (isForGood ? "It can't be undone." : "It goes to the Trash.")
    }

    private func sections(of plan: UninstallPlan) -> [PartList.Section] {
        let parts = (plan.record?.parts ?? []).map {
            PartList.Row(symbol: $0.type == "app" ? "macwindow" : "doc", title: $0.name, detail: $0.detail)
        }
        return [
            PartList.Section(title: "What goes", rows: parts + (plan.record?.steps ?? []).map(PartList.Row.init)),
            PartList.Section(title: "Extras that go too", note: "nothing else needs \(plan.extras.count == 1 ? "it" : "them")", parts: plan.extras),
        ].filter { !$0.rows.isEmpty }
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

extension RemovalStep {
    /// Whether `target` says it all.
    fileprivate var isPath: Bool { [.delete, .trash, .deleteEmptyFolder].contains(action) }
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
