import BrewskiCore
import SwiftUI

/// On the details page of something with known problems. Takes no space otherwise, and then says
/// nothing: not found is not the same as not there.
struct SecurityBanner: View {
    let id: CatalogItem.ID
    let security: SecurityStore

    var body: some View {
        if let report = security.report, let problem = report.problem(of: id) {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(problem.countText).fontWeight(.medium)
                        SeverityBadge(severity: problem.worst)
                    }
                    Text("\(problem.advice(security.fixes(for: problem))) Health has the details.")
                    Text("Found by the security check \(report.date.inWords).").foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.shield.fill").foregroundStyle(.orange)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
