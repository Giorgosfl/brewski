import BrewskiCore
import SwiftUI

/// The things that a change also affects. Can be long, so then only the rows on screen are made.
struct PartList: View {
    struct Row: Equatable {
        let symbol: String
        /// Set when it is something with a picture of its own.
        var item: CatalogItem?
        let title: String
        var detail: String?
        /// At the end of the line, usually a version.
        var note: String?
        /// The version before, if `note` is a newer one.
        var oldNote: String?
        /// `detail` is about something wrong.
        var isProblem = false
        /// The whole of what `title` is short for.
        var help: String?
    }

    struct Section: Identifiable, Equatable {
        let title: String
        /// Beside the title, for example why these are in the list.
        var note: String?
        let rows: [Row]
        /// `false` if the title has it already.
        var showsCount = true

        var id: String { title }

        /// By position, because nothing says that names are unique. And with the title, because the
        /// list mixes up rows of different sections that have the same id.
        fileprivate var identified: [(id: String, row: Row)] {
            rows.enumerated().map { ("\($0.offset) \(title)", $0.element) }
        }

        fileprivate var countedNote: String? {
            let texts = [showsCount ? rows.count.formatted() : nil, note].compactMap(\.self)
            return texts.isEmpty ? nil : texts.joined(separator: " · ")
        }
    }

    let sections: [Section]

    private static let rowHeight: CGFloat = 46
    /// More rows than these get a box that scrolls.
    private static let most = 5

    var body: some View {
        if sections.isEmpty {
            EmptyView()
        } else if sections.reduce(0, { $0 + $1.rows.count }) <= Self.most {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        SheetLabel(title: section.title, note: section.countedNote)
                        VStack(spacing: 0) { rows(of: section) }
                            .padding(.horizontal, 12)
                            .background(Panel(corner: 14))
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if sections.count == 1 { SheetLabel(title: sections[0].title, note: sections[0].countedNote) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(sections) { section in
                            if sections.count > 1 {
                                SheetLabel(title: section.title, note: section.countedNote)
                                    .frame(height: 36, alignment: .bottomLeading)
                            }
                            rows(of: section)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                // Half a row at the end shows that there is more.
                .frame(height: Self.rowHeight * 4.5)
                .background(Panel(corner: 14))
                .clipShape(.rect(cornerRadius: 14))
            }
        }
    }

    private func rows(of section: Section) -> some View {
        ForEach(section.identified, id: \.id) { entry in
            PartRow(row: entry.row)
                .frame(height: Self.rowHeight)
                .overlay(alignment: .bottom) {
                    if entry.id != section.identified.last?.id { Hairline() }
                }
        }
    }
}

extension PartList.Section {
    init(title: String, note: String? = nil, parts: [ChangePart]) {
        self.init(title: title, note: note, rows: parts.map(PartList.Row.init))
    }
}

extension PartList.Row {
    init(_ part: ChangePart) {
        let versions = part.versions
        self.init(
            symbol: part.kind?.symbol ?? "shippingbox",
            item: part.shownItem,
            title: part.displayName,
            detail: part.item?.summary ?? part.kind?.title,
            note: versions?.new ?? part.item?.friendlyVersion,
            oldNote: versions?.old
        )
    }
}

extension ChangePart {
    /// To draw its picture. Also for something that isn't in the catalog, as long as its kind is known.
    var shownItem: CatalogItem? {
        item ?? kind.map { CatalogItem(kind: $0, token: name, displayName: name) }
    }
}

/// One line of a `PartList`, and of a `RowTable`.
struct PartRow: View {
    let row: PartList.Row

    var body: some View {
        HStack(spacing: 10) {
            if let item = row.item {
                ItemIcon(item, size: 28)
            } else {
                Image(systemName: row.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Look.secondText)
                    .frame(width: 28, height: 28)
                    .background(Look.strongFill, in: .rect(cornerRadius: Look.Corner.badge))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(row.title)
                    .font(.system(size: 13.5, weight: .semibold, design: row.item?.kind == .commandLineTool ? .monospaced : .default))
                if let detail = row.detail {
                    HStack(spacing: 4) {
                        if row.isProblem { Image(systemName: "exclamationmark.octagon").font(.system(size: 10.5, weight: .bold)) }
                        Text(detail)
                    }
                    .font(.system(size: 12.5, weight: row.isProblem ? .semibold : .regular))
                    .foregroundStyle(row.isProblem ? Look.bad : Look.secondText)
                }
            }
            Spacer(minLength: 8)
            if let note = row.note {
                Group {
                    if let old = row.oldNote {
                        Text("\(old) → \(Text(note).fontWeight(.semibold).foregroundStyle(Look.text))")
                            .accessibilityLabel("\(old) to \(note)")
                    } else {
                        Text(note)
                    }
                }
                .look(.version)
                .foregroundStyle(Look.secondText)
                .layoutPriority(1)
            }
        }
        .lineLimit(1)
        // The end of a file name says what it is.
        .truncationMode(row.item == nil ? .middle : .tail)
        .help(row.help ?? "")
        .accessibilityElement(children: .combine)
    }
}
