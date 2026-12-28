import BrewskiCore
import SwiftUI

/// One line in the list. Every row has the same three lines, so all are equally high.
struct CatalogRow: View {
    static let height: CGFloat = 60

    /// What the list is for. Decides which version a row shows, and which button.
    enum Purpose { case browse, installed, updates, securityProblems, notChecked, phasingOut }

    let item: CatalogItem
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    /// Set when it is on this Mac.
    var installed: InstalledItem?
    var purpose = Purpose.browse
    let changes: Changes

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.kind.symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    Text(item.displayName)
                        .fontWeight(.medium)
                        // Read out as one, with the button or mark after it as something apart.
                        .accessibilityLabel([item.displayName, summary, lastLine].joined(separator: ", "))
                    // Beside the name only, so the other lines keep their room.
                    Spacer(minLength: 0)
                    status
                }
                .frame(height: 20)
                Group {
                    Text(summary)
                        .font(.callout)
                    Text(lastLine)
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Divider().padding(.leading, 38)
        }
        .accessibilityElement(children: .contain)
    }

    /// Worked out from the item every time, so a reused row can't show what belongs to another.
    @ViewBuilder private var status: some View {
        switch purpose {
        case .browse: browseStatus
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

    @ViewBuilder private var browseStatus: some View {
        switch changes.installer.state(of: item) {
        case .available:
            InstallButton(item: item, installer: changes.installer, showsToken: showsToken)
                .controlSize(.small)
        case .busy(let activity): BusyMark(activity: activity).font(.caption.weight(.medium))
        case .installed: ItemMark.installed
        case .discontinued: ItemMark.unavailable
        // The banner above and the note below the list say it. Never look like "not installed".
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
