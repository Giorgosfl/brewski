import AppKit
import BrewskiCore
import SwiftUI

/// What is known about one item: its problems and whether an update helps, or why it wasn't checked.
/// `installed` is `nil` when nothing is selected.
struct SecurityDetailView: View {
    let installed: InstalledItem?
    let report: SecurityReport
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    let changes: Changes

    var body: some View {
        if let installed {
            ScrollView {
                // One lazy stack with everything in it: a single tool can have hundreds of problems, and
                // only what is on screen is made.
                LazyVStack(alignment: .leading, spacing: 16) {
                    header(installed)
                    if let problem = report.problem(of: installed.id) {
                        whatToDo(problem)
                        if problem.isAboutNewest { explanation(of: .aboutNewest) }
                        Text(problem.countText).font(.headline).accessibilityAddTraits(.isHeader)
                        // By position, because nothing says that names are unique.
                        ForEach(problem.vulnerabilities.indices, id: \.self) { index in
                            let vulnerability = problem.vulnerabilities[index]
                            VulnerabilityRow(
                                vulnerability: vulnerability, fix: changes.security.fix(for: vulnerability, of: problem))
                        }
                    } else if let reason = report.reason(of: installed.id) {
                        explanation(of: reason)
                    }
                }
                .padding(24)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Starts at the top again for every item.
            .id(installed.id)
        } else {
            ContentUnavailableView(
                "Nothing selected",
                systemImage: "sidebar.right",
                description: Text("Choose something from the list to read about it.")
            )
        }
    }

    private func header(_ installed: InstalledItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(installed.item.displayName)
                .font(.largeTitle.bold())
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                Label(installed.item.kind.title, systemImage: installed.item.kind.symbol)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(installed.item.kind.title)
                    .accessibilityAddTraits(.isStaticText)
                if installed.isHeld { ItemMark.held }
            }
            if !facts(installed).isEmpty {
                Text(facts(installed)).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func facts(_ installed: InstalledItem) -> String {
        let version = installed.version.flatMap { $0 == "latest" ? nil : "Installed version: \($0)" }
        return [version, showsToken ? installed.item.token : nil].compactMap(\.self).joined(separator: " · ")
    }

    private func whatToDo(_ problem: SecurityReport.Problem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(problem.advice(changes.security.fixes(for: problem))).textSelection(.enabled)
            if changes.updates.item(problem.id) == nil { howRecent }
            if let activity = changes.activity(of: problem.id) { BusyMark(activity: activity) }
            UpdateArea(item: problem.installed.item, showsToken: showsToken, changes: changes)
            if problem.installed.isHeld { HoldButton(installed: problem.installed, updater: changes.updater) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// "No newer version" is only as good as the list it is based on.
    private var howRecent: some View {
        Text(changes.updates.lastChecked.map { "Brewski last checked for updates \($0.inWords)." }
            ?? "Brewski hasn't checked for updates yet, so there may be one. You can do that in Updates.")
            .foregroundStyle(.secondary)
    }

    private func explanation(of reason: SecurityReport.Reason) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NotCheckedBadge()
            Text(reason.explanation)
            if reason.isSolvedByScan {
                Text("Check again to look it up.")
            } else if reason != .aboutNewest {
                Text("It may or may not have known problems.")
            } else {
                Text("Updating it, and then checking again, gives a proper answer.")
            }
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// One known problem, with a link to read more.
private struct VulnerabilityRow: View {
    let vulnerability: Vulnerability
    let fix: SecurityFix

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                SeverityBadge(severity: vulnerability.severity)
                if let page = vulnerability.page {
                    Link(destination: page) { Text(vulnerability.id) }
                        .pointerStyle(.link)
                        .help("Read about it on osv.dev, in your browser")
                        .contextMenu {
                            Button("Copy Link") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(page.absoluteString, forType: .string)
                            }
                        }
                        .accessibilityHint("Opens osv.dev in your browser")
                } else {
                    Text(vulnerability.id).textSelection(.enabled)
                }
            }
            Text(vulnerability.summary ?? "The database gives no description.").textSelection(.enabled)
            Group {
                if case .available(let version, _) = fix {
                    Text("\(vulnerability.fixText) The update to \(version) should have it.")
                } else {
                    Text(vulnerability.fixText)
                }
                if !vulnerability.aliases.isEmpty {
                    Text("Also known as \(vulnerability.aliases.joined(separator: ", "))")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
    }
}
