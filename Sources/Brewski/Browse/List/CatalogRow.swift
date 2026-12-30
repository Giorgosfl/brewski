import BrewskiCore
import SwiftUI

/// One line in a list. What it says and how high it is depends on what the list is for.
struct CatalogRow: View {
    static let height: CGFloat = 60
    static let iconSize: CGFloat = 40
    /// From the edge of the row to what is in it. The colour under the pointer fills this too.
    static let inset: CGFloat = 12
    /// Kind and version only get columns of their own in rows at least this wide.
    static let columnsFrom: CGFloat = 660
    static let kindWidth: CGFloat = 132
    static let versionWidth: CGFloat = 112
    static let statusWidth: CGFloat = 100

    /// What the list is for. Decides which version a row shows, and which button.
    enum Purpose {
        case browse, installed, updates, securityProblems, notChecked

        var height: CGFloat {
            switch self {
            case .browse: CatalogRow.height
            case .installed, .notChecked: 52
            case .updates, .securityProblems: 66
            }
        }

        fileprivate var iconSize: CGFloat {
            switch self {
            case .browse: CatalogRow.iconSize
            case .installed, .notChecked: 36
            case .updates, .securityProblems: 44
            }
        }

        /// So the versions are in line with each other. A button and a word fit in it.
        fileprivate var statusWidth: CGFloat {
            switch self {
            case .browse: CatalogRow.statusWidth
            case .installed: 126
            case .updates, .securityProblems: 204
            case .notChecked: 112
            }
        }
    }

    let item: CatalogItem
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    /// Set when it is on this Mac.
    var installed: InstalledItem?
    /// Everything on this Mac, to say what needs an extra.
    var contents: InstalledContents?
    var purpose = Purpose.browse
    var hasLine = true
    let changes: Changes
    /// Opens its page, for VoiceOver. A click is for the table.
    var open: (() -> Void)?

    var body: some View {
        GeometryReader { place in
            HStack(spacing: 13) {
                ItemIcon(item, size: purpose.iconSize)
                if purpose == .browse {
                    browseContent(hasColumns: place.size.width - 2 * Self.inset >= Self.columnsFrom)
                } else {
                    otherContent(hasRoom: place.size.width - 2 * Self.inset >= Self.columnsFrom)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, Self.inset)
            .frame(width: place.size.width, height: place.size.height)
        }
        .overlay(alignment: .bottom) {
            if hasLine { Hairline().padding(.horizontal, Self.inset) }
        }
        .foregroundStyle(Look.text)
        .buttonStyle(.look())
        .accessibilityElement(children: .contain)
    }

    private var name: some View {
        Text(item.displayName).look(.rowName(isTool: item.kind == .commandLineTool))
    }

    private func browseContent(hasColumns: Bool) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                name
                HStack(spacing: 0) {
                    Text(hasColumns ? summary : "\(item.kind.title) · \(summary)")
                    if showsToken {
                        // Never cut off, because it is what tells this one from the others.
                        Text(" · \(Text(item.token).font(.system(size: 12.5, design: .monospaced)))").layoutPriority(1)
                    }
                }
                .look(.description)
                .foregroundStyle(Look.secondText)
            }
            // Read out as one, with the button or mark after it as something apart.
            .accessibilityElement()
            .accessibilityLabel(
                [item.displayName, summary, item.kind.title, showsToken ? "name in Homebrew: \(item.token)" : nil, version]
                    .compactMap(\.self).joined(separator: ", "))
            .accessibilityAddTraits(open == nil ? .isStaticText : .isButton)
            .accessibilityHint(open == nil ? "" : "Opens its page")
            .accessibilityAction { open?() }
            Spacer(minLength: 12)
            if hasColumns {
                Text(item.kind.title)
                    .look(.description)
                    .frame(width: Self.kindWidth, alignment: .leading)
                    .foregroundStyle(Look.secondText)
                    .accessibilityHidden(true)
                Text(version ?? "")
                    .look(.version)
                    .frame(width: Self.versionWidth, alignment: .trailing)
                    .foregroundStyle(Look.secondText)
                    .accessibilityHidden(true)
                status.frame(width: Self.statusWidth + 8, alignment: .trailing)
            } else {
                status
            }
        }
    }

    // MARK: In the other sections

    private func otherContent(hasRoom: Bool) -> some View {
        HStack(spacing: hasRoom ? 18 : 12) {
            HStack(spacing: hasRoom ? 18 : 12) {
                Group {
                    if purpose == .notChecked, hasRoom {
                        HStack(alignment: .firstTextBaseline, spacing: 11) {
                            name.layoutPriority(1)
                            secondLine.look(.description).foregroundStyle(Look.secondText)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            name
                            secondLine.look(.description).foregroundStyle(Look.secondText)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let version {
                    Text(Self.versionText(version)).look(.version).foregroundStyle(Look.secondText).layoutPriority(1)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(spoken)
            .accessibilityAddTraits(open == nil ? .isStaticText : .isButton)
            .accessibilityHint(open == nil ? "" : "Opens its page")
            .accessibilityAction { open?() }
            HStack(spacing: 10) { otherStatus }
                .look(.status)
                .buttonStyle(.look())
                .fixedSize()
                .frame(minWidth: hasRoom ? purpose.statusWidth : nil, alignment: .trailing)
            if purpose == .installed {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Look.secondText)
                    .padding(.leading, hasRoom ? -8 : -4)
                    .accessibilityHidden(true)
            }
        }
    }

    /// What it is, and in red what is wrong with it.
    private var secondLine: Text {
        let line = [detail, showsToken ? item.token : nil].compactMap(\.self).joined(separator: " · ")
        guard let alarm else { return Text(line) }
        let words = Text("\(Image(systemName: "exclamationmark.octagon")) \(alarm.text)")
            .fontWeight(.semibold).foregroundStyle(alarm.isBad ? Look.bad : Look.warning)
        return line.isEmpty ? words : Text("\(line) · \(words)")
    }

    private var spoken: String {
        [item.displayName, detail, alarm?.text, showsToken ? "name in Homebrew: \(item.token)" : nil,
         version?.replacing(" → ", with: " to ")]
            .compactMap(\.self).joined(separator: ", ")
    }

    /// The new one stands out: that is what it is about.
    static func versionText(_ version: String) -> AttributedString {
        var text = AttributedString(version)
        if let arrow = text.range(of: " → ") {
            text[arrow.upperBound...].foregroundColor = Look.text
            text[arrow.upperBound...].font = .system(size: 12.5, weight: .bold, design: .monospaced)
        }
        return text
    }

    /// Worked out from the item every time, so a reused row can't show what belongs to another.
    @ViewBuilder private var status: some View {
        ItemStatus(item: item, showsToken: showsToken, changes: changes)
    }

    @ViewBuilder private var otherStatus: some View {
        if let activity = changes.activity(of: item.id) {
            busy(activity)
        } else {
            switch purpose {
            case .browse: EmptyView()
            case .installed: installedStatus
            case .updates: updateStatus
            case .securityProblems:
                if let problem = securityProblem {
                    LevelBadge(problem.worst)
                    updateButton
                }
            case .notChecked: LevelBadge(title: "Not checked", level: .notChecked)
            }
        }
    }

    @ViewBuilder private func busy(_ activity: ItemActivity) -> some View {
        if purpose == .updates, activity == .waiting {
            StatusLabel(title: "Waiting its turn", symbol: "clock")
        } else if purpose == .updates {
            let steps = changes.queue.job(for: item.id)?.steps
            if activity == .working, let position = steps?.position, let text = steps?.text {
                Pour(steps: PourStep.steps(BrewSteps.titles, at: position), showsTitles: false).frame(width: 110)
                Text(text).foregroundStyle(Look.text).accessibilityHidden(true)
            } else {
                PouringTube(label: activity.title).frame(width: 110)
                Text(activity.title).foregroundStyle(Look.text).accessibilityHidden(true)
            }
        } else {
            BusyMark(activity: activity)
        }
    }

    @ViewBuilder private var updateButton: some View {
        if changes.updater.state(of: item.id) == .available {
            UpdateButton(item: item, updater: changes.updater, showsToken: showsToken).disabled(Connection.shared.isOffline)
        }
    }

    @ViewBuilder private var installedStatus: some View {
        if installed?.isHeld == true {
            StatusLabel.held
        } else if changes.updates.item(item.id) != nil, changes.updater.state(of: item.id) == .available {
            updateButton
        } else if let stage = changes.phasingOut.report?.entry(item.id)?.stage {
            StatusLabel(stage)
        } else if installed?.updatesItself == true {
            StatusLabel.updatesItself
        }
    }

    @ViewBuilder private var updateStatus: some View {
        switch changes.updater.state(of: item.id) {
        case .available:
            if installed?.updatesItself == true { StatusLabel.updatesItself }
            if let severity = changes.security.severityFixed(byUpdating: item.id) {
                LevelBadge(severity).accessibilityLabel("Severity: \(severity.title)")
            }
            updateButton
        case .held:
            StatusLabel.held
            if let installed {
                Button("Let It Update") { changes.updater.setHeld(false, installed.id) }
                    .disabled(!changes.updater.canHold(installed.id))
                    .help("Stop holding it, and include it in updates again")
                    .accessibilityLabel("Let \(item.displayName) update")
                    .id(item.id)
            }
        case .nothingNewer:
            if changes.updater.result(of: item.id)?.isUpdated == true {
                StatusLabel(title: "Updated", symbol: "checkmark.circle", tone: .good)
            } else if installed?.source?.needsApproval == true {
                LevelBadge(title: "Not checked", level: .notChecked)
            }
        // Something else on the screen says it.
        case .busy, .noHomebrew, .unknown: EmptyView()
        }
    }

    private var securityProblem: SecurityReport.Problem? { changes.security.report?.problem(of: item.id) }

    /// What it does in Browse, and otherwise what matters there.
    private var summary: String { item.summary ?? "No description" }

    private var detail: String? {
        let unapproved = installed?.source?.needsApproval == true ? "Its source isn't approved" : nil
        return switch purpose {
        case .browse: summary
        case .installed:
            unapproved ?? (installed?.isExtra == true ? contents?.neededByText(item.id) : nil) ?? summary
        case .updates: [item.kind.title, unapproved].compactMap(\.self).joined(separator: " · ")
        case .securityProblems:
            securityProblem.map { [$0.rowSummary, $0.shortAdvice(changes.security.fixes(for: $0))].joined(separator: " · ") }
        case .notChecked: changes.security.report?.reason(of: item.id)?.title
        }
    }

    private var alarm: (text: String, isBad: Bool)? {
        guard let problem = securityProblem else { return nil }
        let words = problem.levelInSentence
        switch purpose {
        case .browse, .securityProblems, .notChecked: return nil
        case .installed: return (words.prefix(1).uppercased() + words.dropFirst(), problem.worst >= .high)
        case .updates:
            return changes.security.isSolvedByUpdate(problem) ? ("Fixes the \(words)", problem.worst >= .high) : nil
        }
    }

    private var version: String? {
        switch purpose {
        case .browse: item.friendlyVersion
        // Without what was just updated: with an arrow it would look as if that is still waiting.
        case .installed: changes.updates.item(item.id)?.versionText ?? installed?.friendlyVersion
        case .updates:
            changes.updates.item(item.id)?.versionText ?? changes.updater.result(of: item.id)?.versionText
                ?? installed?.friendlyVersion
        case .securityProblems: installed?.friendlyVersion
        case .notChecked: nil
        }
    }
}

extension StatusLabel {
    static let held = StatusLabel(title: "Held", symbol: "pin")
    static let updatesItself = StatusLabel(title: "Updates itself", symbol: "arrow.clockwise")

    /// How far along Homebrew is with dropping something.
    init(_ stage: PhasingOutStage) {
        self.init(title: stage.title, symbol: stage.symbol, tone: stage == .phasingOut ? .warning : .plain)
    }
}

extension PhasingOutStage {
    var symbol: String {
        switch self {
        case .unavailable: "minus.circle"
        case .phasingOut: "exclamationmark.triangle"
        }
    }
}

extension LevelBadge {
    init(_ severity: Vulnerability.Severity) {
        let level: Level = switch severity {
        case .critical: .critical
        case .high: .high
        case .medium: .medium
        case .low, .unknown: .low
        }
        self.init(title: severity.title, level: level)
    }
}
