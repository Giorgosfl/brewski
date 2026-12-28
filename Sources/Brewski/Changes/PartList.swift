import BrewskiCore
import SwiftUI

/// The things that a change also affects. Can be long, so only the rows on screen are made.
struct PartList: View {
    struct Section: Identifiable {
        let title: String
        let parts: [InstallPlan.Part]

        var id: String { title }
    }

    let sections: [Section]

    var body: some View {
        List {
            ForEach(sections) { section in
                SwiftUI.Section {
                    // By position: nothing says that names are unique.
                    ForEach(section.parts.indices, id: \.self) { PartRow(part: section.parts[$0]) }
                } header: {
                    // With one section, the text above the list already says what this is.
                    if sections.count > 1 { Text(section.title) }
                }
            }
        }
        .listStyle(.bordered)
        .frame(height: height)
    }

    private var height: CGFloat {
        let rows = sections.reduce(0) { $0 + $1.parts.count }
        let headers = sections.count > 1 ? sections.count : 0
        return min(220, CGFloat(rows) * 38 + CGFloat(headers) * 30 + 12)
    }
}

private struct PartRow: View {
    let part: InstallPlan.Part

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: part.kind?.symbol ?? "shippingbox")
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(part.displayName)
                if let summary = part.item?.summary ?? part.kind?.title {
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let version {
                Text(version).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var version: String? {
        guard let version = part.version else { return part.item?.friendlyVersion }
        return part.oldVersion.map { "\($0) → \(version)" } ?? version
    }
}
