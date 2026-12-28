import BrewskiCore
import SwiftUI

/// Known security problems in what is installed, and just as clearly what nobody looked at.
struct SecurityView: View {
    let changes: Changes
    let catalog: CatalogStore
    let homebrew: HomebrewModel

    @ViewState private var selection: CatalogItem.ID?

    private var security: SecurityStore { changes.security }

    var body: some View {
        if case .missing = homebrew.status {
            // The banner above says where to get it.
            ContentUnavailableView(
                "Nothing to check without Homebrew",
                systemImage: "mug",
                description: Text("Once Homebrew is on this Mac, you can check what you install with it for known security problems.")
            )
        } else if let report = security.report, let installed = changes.installed.contents {
            VStack(spacing: 0) {
                header(report)
                Divider()
                list(report, installed)
                note(report)
            }
        } else if security.activity != nil {
            VStack(spacing: 14) {
                ProgressView()
                progressText
                stopButton
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if security.lastScanned != nil {
            withoutInstalled
        } else {
            beforeFirstScan
        }
    }

    // MARK: Without a result

    /// Also after a first scan that failed. Then the failure comes first.
    private var beforeFirstScan: some View {
        ContentUnavailableView {
            if security.problem == nil {
                Label("Not checked yet", systemImage: "shield")
            } else {
                Label("The check didn't work", systemImage: "exclamationmark.triangle")
            }
        } description: {
            VStack(spacing: 10) {
                if let problem = security.problem {
                    Text(words(of: problem)).foregroundStyle(.primary).textSelection(.enabled)
                    Text("Nothing is known yet about security problems in what you have installed.")
                } else {
                    Text("Homebrew can look up whether your command-line tools have known security problems.")
                }
                Text(SecurityPrivacy.full)
            }
            .frame(maxWidth: 520)
        } actions: {
            Button(security.problem == nil ? "Check for Security Problems" : "Try Again", action: security.scan)
                .buttonStyle(.borderedProminent)
                .disabled(!security.canScan)
        }
    }

    /// There is a result, but nothing to match it with.
    @ViewBuilder private var withoutInstalled: some View {
        if changes.installed.problem != nil, !changes.installed.isRefreshing {
            ContentUnavailableView {
                Label("Couldn't check what is installed", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Without that, Brewski can't tell whether the last security check still applies.")
            } actions: {
                Button("Try Again") { changes.installed.startRefresh() }
            }
        } else if case .notWorking = homebrew.status {
            ContentUnavailableView(
                "Couldn't check what is installed",
                systemImage: "exclamationmark.triangle",
                description: Text("Homebrew isn't responding.")
            )
        } else {
            ProgressView("Looking at what is installed…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: Above the list

    private func header(_ report: SecurityReport) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(report.headline).font(.headline)
                Group {
                    if security.activity == nil {
                        Text("Last checked \(report.date.inWords). \(report.coverage)")
                    } else {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            progressText
                        }
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                Text(SecurityPrivacy.short)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if security.activity == nil {
                Button("Check Again", action: security.scan)
                    .disabled(!security.canScan)
                    .help("Look up again whether there are known security problems")
            } else {
                stopButton
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var progressText: some View {
        Text(security.activity == .stopping
            ? "Stopping…" : "Asking the online database about your command-line tools. This can take a few minutes.")
    }

    private var stopButton: some View {
        Button("Stop", action: security.stop)
            .disabled(security.activity == .stopping)
            .help("Stop checking. The last result stays.")
    }

    // MARK: The list

    private func sections(_ report: SecurityReport) -> [CatalogTable.Section] {
        func title(_ words: String, _ count: Int) -> String { "\(words) (\(count.formatted()))" }
        return [
            CatalogTable.Section(
                title: title("Known problems", report.problems.count),
                items: report.problems.map(\.installed.item), purpose: .securityProblems),
            CatalogTable.Section(
                title: title("Command-line tools not checked", report.uncheckedTools.count), items: report.uncheckedTools),
            CatalogTable.Section(title: title("Apps not checked", report.uncheckedApps.count), items: report.uncheckedApps),
        ].filter { !$0.items.isEmpty }
    }

    @ViewBuilder private func list(_ report: SecurityReport, _ installed: InstalledContents) -> some View {
        let sections = sections(report)
        if sections.isEmpty {
            ContentUnavailableView(
                report.headline, systemImage: "shield",
                description: Text("New problems are found all the time, so check again now and then.")
            )
            .frame(maxHeight: .infinity)
        } else {
            let selected = selection.flatMap(installed.item).flatMap { item in
                report.problem(of: item.id) != nil || report.reason(of: item.id) != nil ? item : nil
            }
            let lookAlikes = catalog.lookAlikes.union(installed.lookAlikes)
            HSplitView {
                CatalogTable(
                    sections: sections,
                    lookAlikes: lookAlikes,
                    installed: installed,
                    purpose: .notChecked,
                    changes: changes,
                    place: .stays,
                    selection: $selection
                )
                .frame(minWidth: 280, idealWidth: 360, maxWidth: 480, maxHeight: .infinity)
                SecurityDetailView(
                    installed: selected,
                    report: report,
                    showsToken: selected.map { $0.id.token.contains("/") || lookAlikes.contains($0.id) } ?? false,
                    changes: changes
                )
                .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
            }
            // The details belong to a row, so they close when it is gone.
            .onChange(of: selected == nil) { _, isGone in
                if isGone { selection = nil }
            }
        }
    }

    // MARK: Below the list

    @ViewBuilder private func note(_ report: SecurityReport) -> some View {
        if let problem = security.problem {
            NoteBar(
                "The new check didn't work, so this is still the result from \(report.date.inWords). \(words(of: problem))",
                isBusy: !security.canScan,
                tryAgain: security.scan
            )
        } else if changes.installed.problem != nil {
            NoteBar(
                "Couldn't check what is installed just now. This may be out of date.",
                isBusy: changes.installed.isRefreshing
            ) {
                changes.installed.startRefresh()
            }
        }
    }

    private func words(of problem: SecurityScanProblem) -> String {
        [problem.report.message, problem.report.advice].compactMap(\.self).joined(separator: " ")
    }
}
