import AppKit
import BrewskiCore
import SwiftUI

/// On the page of something with known problems: what they are and whether an update helps. Takes no space
/// otherwise, and then says nothing: not found is not the same as not there.
struct SecurityBanner: View {
    let installed: InstalledItem
    let changes: Changes

    @ViewState private var showsAll = false

    /// A single tool can have hundreds.
    private static let most = 3

    var body: some View {
        if let report = changes.security.report, let problem = report.problem(of: installed.id) {
            NoteBox(tone: problem.worst >= .high ? .bad : .warning, symbol: "exclamationmark.octagon") {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(problem.countText).bold()
                            LevelBadge(problem.worst).accessibilityLabel("Severity: \(problem.worst.title)")
                        }
                        Text(problem.advice(changes.security.fixes(for: problem)))
                        if problem.isAboutNewest { Text(SecurityReport.Reason.aboutNewest.explanation) }
                        Text("Found by the security check \(report.date.inWords). \(howRecent)").foregroundStyle(Look.secondText)
                    }
                    .textSelection(.enabled)
                    // By position, because nothing says that names are unique.
                    ForEach(problem.vulnerabilities.prefix(Self.most).indices, id: \.self) { index in
                        Hairline()
                        row(problem, index)
                    }
                    if problem.vulnerabilities.count > Self.most {
                        Button("Show All \(problem.vulnerabilities.count.formatted())") { showsAll = true }
                            .buttonStyle(.look())
                            .popover(isPresented: $showsAll) { all(problem) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .contain)
        }
    }

    private func row(_ problem: SecurityReport.Problem, _ index: Int) -> some View {
        let vulnerability = problem.vulnerabilities[index]
        return VulnerabilityRow(vulnerability: vulnerability, fix: changes.security.fix(for: vulnerability, of: problem))
    }

    private func all(_ problem: SecurityReport.Problem) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(problem.vulnerabilities.indices, id: \.self) { index in
                    if index > 0 { Hairline() }
                    row(problem, index)
                }
            }
            .padding(18)
        }
        .foregroundStyle(Look.text)
        .frame(width: 460, height: 420)
    }

    /// "No newer version" is only as good as the list it is based on.
    private var howRecent: String {
        guard changes.updates.item(installed.id) == nil else { return "" }
        return changes.updates.lastChecked.map { "Brewski last checked for updates \($0.inWords)." }
            ?? "Brewski hasn't checked for updates yet, so there may be one."
    }
}

/// One known problem, with a link to read more.
private struct VulnerabilityRow: View {
    let vulnerability: Vulnerability
    let fix: SecurityFix

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let page = vulnerability.page {
                    HomepageLink(url: page, text: vulnerability.id).fontWeight(.semibold)
                } else {
                    Text(vulnerability.id).fontWeight(.semibold).textSelection(.enabled)
                }
                LevelBadge(vulnerability.severity).accessibilityLabel("Severity: \(vulnerability.severity.title)")
            }
            Text(vulnerability.summary ?? "The database gives no description.")
            Group {
                if case .available(let version, _) = fix {
                    Text("\(vulnerability.fixText) The update to \(version) should have it.")
                } else {
                    Text(vulnerability.fixText)
                }
                if !vulnerability.aliases.isEmpty { Text("Also known as \(vulnerability.aliases.joined(separator: ", "))") }
            }
            .look(.description)
            .foregroundStyle(Look.secondText)
        }
        .look(.body)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
