import AppKit
import SwiftUI

/// A list like `PartList` for a whole section of the window, however long: only the rows on screen
/// exist, and they are reused. Built as `CatalogTable` is, for rows that aren't catalog items.
struct RowTable: NSViewRepresentable {
    let sections: [PartList.Section]
    /// Read out as the name of the list.
    let label: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let table = context.coordinator.table
        table.addTableColumn(NSTableColumn(identifier: RowCell.identifier))
        table.headerView = nil
        table.style = .inset
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.floatsGroupRows = false
        table.setAccessibilityLabel(label)
        table.dataSource = context.coordinator
        table.delegate = context.coordinator

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.show(sections)
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        let table = NSTableView()
        private var sections: [PartList.Section] = []

        func show(_ new: [PartList.Section]) {
            // Stays where it is scrolled to, as far as there still is something there.
            guard new != sections else { return }
            sections = new
            table.reloadData()
        }

        private enum Content {
            case title(String)
            case row(PartList.Row)
        }

        private func content(at row: Int) -> Content? {
            var index = row
            for section in sections {
                if index == 0 { return .title(section.title) }
                if index <= section.rows.count { return .row(section.rows[index - 1]) }
                index -= section.rows.count + 1
            }
            return nil
        }

        private func isTitle(_ row: Int) -> Bool {
            if case .title = content(at: row) { true } else { false }
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            sections.reduce(0) { $0 + $1.rows.count + 1 }
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            switch content(at: row) {
            case nil: return nil
            case .title(let title): return TitleCell(title)
            case .row(let row):
                let cell = tableView.makeView(withIdentifier: RowCell.identifier, owner: nil) as? RowCell ?? RowCell()
                cell.row = row
                return cell
            }
        }

        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { isTitle(row) ? 32 : 40 }

        func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool { isTitle(row) }

        /// There is nothing to do with a single row.
        func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }
    }
}

private final class RowCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("row")

    var row: PartList.Row? {
        didSet { host.rootView = row.map(PartRow.init) }
    }

    private let host = NSHostingView<PartRow?>(rootView: nil)

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        // The table decides the size, so there is no need to measure every row.
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not used")
    }
}
