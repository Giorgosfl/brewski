import BrewskiCore
import SwiftUI

/// The things that a change also affects. Can be long, so only the rows on screen are made.
struct PartList: View {
    struct Row {
        let symbol: String
        let title: String
        var detail: String?
        /// At the end of the line, usually a version.
        var note: String?
        /// The whole of what `title` is short for.
        var help: String?
    }

    struct Section: Identifiable {
        let title: String
        let rows: [Row]

        var id: String { title }

        /// By position, because nothing says that names are unique. And with the title, because the
        /// list mixes up rows of different sections that have the same id.
        fileprivate var identified: [(id: String, row: Row)] {
            rows.enumerated().map { ("\($0.offset) \(title)", $0.element) }
        }
    }

    let sections: [Section]

    var body: some View {
        List {
            ForEach(sections) { section in
                SwiftUI.Section {
                    ForEach(section.identified, id: \.id) { PartRow(row: $0.row) }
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
        let rows = sections.reduce(0) { $0 + $1.rows.count }
        let headers = sections.count > 1 ? sections.count : 0
        return min(220, CGFloat(rows) * 38 + CGFloat(headers) * 30 + 12)
    }
}

extension PartList.Section {
    init(title: String, parts: [ChangePart]) {
        self.init(title: title, rows: parts.map(PartList.Row.init))
    }
}

extension PartList.Row {
    init(_ part: ChangePart) {
        let version = part.version.map { version in part.oldVersion.map { "\($0) → \(version)" } ?? version }
        self.init(
            symbol: part.kind?.symbol ?? "shippingbox",
            title: part.displayName,
            detail: part.item?.summary ?? part.kind?.title,
            note: version ?? part.item?.friendlyVersion
        )
    }
}

private struct PartRow: View {
    let row: PartList.Row

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: row.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(row.title)
                if let detail = row.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let note = row.note {
                Text(note).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .lineLimit(1)
        .truncationMode(.middle)
        .help(row.help ?? "")
        .accessibilityElement(children: .combine)
    }
}
