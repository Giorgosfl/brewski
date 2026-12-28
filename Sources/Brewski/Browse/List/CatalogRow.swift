import BrewskiCore
import SwiftUI

/// One line in a list. All rows are equally high, whatever they are for.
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
    enum Purpose { case browse, installed, updates, securityProblems, notChecked, phasingOut }

    let item: CatalogItem
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    /// Set when it is on this Mac.
    var installed: InstalledItem?
    var purpose = Purpose.browse
    let changes: Changes
    /// Opens its page, for VoiceOver. A click is for the table.
    var open: (() -> Void)?

    var body: some View {
        GeometryReader { place in
            HStack(spacing: 13) {
                ItemIcon(item, size: Self.iconSize)
                if purpose == .browse {
                    browseContent(hasColumns: place.size.width - 2 * Self.inset >= Self.columnsFrom)
                } else {
                    otherContent
                }
            }
            .lineLimit(1)
            .padding(.horizontal, Self.inset)
            .frame(width: place.size.width, height: place.size.height)
        }
        .overlay(alignment: .bottom) { Hairline().padding(.horizontal, Self.inset) }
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

    /// In the narrower lists of the other sections, with a third line for what matters there.
    private var otherContent: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 8) {
                name.accessibilityLabel([item.displayName, summary, lastLine].joined(separator: ", "))
                // Beside the name only, so the other lines keep their room.
                Spacer(minLength: 0)
                status.buttonStyle(.look(.quiet, .small)).layoutPriority(1)
            }
            .frame(height: 20)
            Group {
                Text(summary).font(.system(size: 12.5))
                Text(lastLine).font(.system(size: 11.5))
            }
            .foregroundStyle(Look.secondText)
            .accessibilityHidden(true)
        }
    }

    /// Worked out from the item every time, so a reused row can't show what belongs to another.
    @ViewBuilder private var status: some View {
        switch purpose {
        case .browse: ItemStatus(item: item, showsToken: showsToken, changes: changes)
        case .installed: installedStatus
        case .updates: updateStatus
        case .securityProblems: securityStatus
        case .notChecked: NotCheckedBadge()
        case .phasingOut: phasingOutStatus
        }
    }

    @ViewBuilder private var securityStatus: some View {
        if let activity = changes.activity(of: item.id) {
            BusyMark(activity: activity).font(.caption.weight(.medium))
        } else if let securityProblem {
            SeverityBadge(severity: securityProblem.worst)
        }
    }

    @ViewBuilder private var phasingOutStatus: some View {
        if let activity = changes.activity(of: item.id) {
            BusyMark(activity: activity).font(.caption.weight(.medium))
        } else if let stage = changes.phasingOut.report?.entry(item.id)?.stage {
            StageBadge(stage: stage)
        }
    }

    @ViewBuilder private var installedStatus: some View {
        if let activity = changes.activity(of: item.id) {
            BusyMark(activity: activity).font(.caption.weight(.medium))
        } else if installed?.isHeld == true {
            ItemMark.held
        } else if installed?.isExtra == false, changes.uninstaller.state(of: item.id) == .available {
            // Extras are almost always needed by something, so only their details offer it.
            UninstallButton(item: item, uninstaller: changes.uninstaller, showsToken: showsToken)
                .controlSize(.small)
        }
    }

    @ViewBuilder private var updateStatus: some View {
        switch changes.updater.state(of: item.id) {
        case .available:
            UpdateButton(item: item, updater: changes.updater, showsToken: showsToken, isAgain: failure != nil)
                .controlSize(.small)
        case .busy(let activity): BusyMark(activity: activity).font(.caption.weight(.medium))
        case .held: ItemMark.held
        case .nothingNewer:
            if changes.updater.result(of: item.id)?.isUpdated == true { ItemMark.updated }
        // The banner above and the note below the list say it.
        case .noHomebrew, .unknown: EmptyView()
        }
    }

    private var failure: UpdateResult? {
        purpose == .updates ? changes.updater.failures.first { $0.id == item.id } : nil
    }

    private var securityProblem: SecurityReport.Problem? {
        purpose == .securityProblems ? changes.security.report?.problem(of: item.id) : nil
    }

    private var summary: String {
        switch purpose {
        case .browse, .installed, .updates: failure?.report.message ?? sourceNote ?? item.summary ?? "No description"
        case .securityProblems: securityProblem?.rowSummary ?? ""
        case .notChecked: changes.security.report?.reason(of: item.id)?.title ?? ""
        case .phasingOut:
            NoticeWording(item, isGone: changes.phasingOut.report?.entry(item.id)?.isGone == true)?.shortReason ?? ""
        }
    }

    private var sourceNote: String? {
        installed?.source?.needsApproval == true ? "Its source isn't approved" : nil
    }

    private var version: String? {
        switch purpose {
        case .browse: item.friendlyVersion
        case .installed, .securityProblems, .notChecked, .phasingOut: installed.map(\.friendlyVersion) ?? item.friendlyVersion
        case .updates: changes.updates.item(item.id)?.versionText ?? changes.updater.result(of: item.id)?.versionText
            ?? installed?.friendlyVersion
        }
    }

    /// The version comes last, so it is what gets cut off when there isn't enough room. Except where
    /// it is about new versions: `26.15.1_2 → 26.15.1_3` has its only difference at the end.
    private var lastLine: String {
        let name = showsToken ? item.token : nil
        let parts = switch purpose {
        case .browse, .installed, .notChecked, .phasingOut: [item.kind.title, name, version]
        case .updates: [version, item.kind.title, name]
        // All of these are command-line tools.
        case .securityProblems:
            [
                version, securityProblem.map { $0.shortAdvice(changes.security.fixes(for: $0)) },
                changes.updates.item(item.id)?.isHeld == true ? "Held" : nil, name,
            ]
        }
        return parts.compactMap(\.self).joined(separator: " · ")
    }
}
