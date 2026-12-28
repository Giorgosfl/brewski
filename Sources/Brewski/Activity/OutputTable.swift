import AppKit
import BrewskiCore
import SwiftUI

/// The text a command prints. Only the rows on screen exist, however long it gets.
///
/// A table from AppKit, for the same reason as `CatalogTable`: new content only costs the rows
/// on screen. Long lines are cut into rows beforehand, so every row is equally high.
struct OutputTable: NSViewRepresentable {
    let output: BrewOutput
    /// For something that is still being written. Otherwise it starts at the top.
    var followsEnd = true

    static let rowHeight: CGFloat = 18

    func makeCoordinator() -> Coordinator { Coordinator(followsEnd: followsEnd) }

    func makeNSView(context: Context) -> NSScrollView { context.coordinator.scrollView }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.show(output)
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        let scrollView = NSScrollView()

        private static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        private static let characterWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        /// The room around the text of a row, on both sides together.
        private static let margins: CGFloat = 28

        private let table = NSTableView()
        private var output = BrewOutput()
        private var rows = OutputRows()

        private let followsEnd: Bool

        init(followsEnd: Bool) {
            self.followsEnd = followsEnd
            super.init()
            table.addTableColumn(NSTableColumn(identifier: OutputCell.identifier))
            table.headerView = nil
            table.style = .plain
            table.rowHeight = OutputTable.rowHeight
            table.intercellSpacing = .zero
            table.backgroundColor = .clear
            table.selectionHighlightStyle = .none
            table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
            table.setAccessibilityLabel("Output")
            table.dataSource = self
            table.delegate = self

            scrollView.documentView = table
            scrollView.hasVerticalScroller = true
            scrollView.drawsBackground = false
            scrollView.automaticallyAdjustsContentInsets = false
            scrollView.contentInsets = NSEdgeInsets(top: 9, left: 0, bottom: 9, right: 0)
            scrollView.contentView.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(widthMayHaveChanged),
                name: NSView.frameDidChangeNotification,
                object: scrollView.contentView
            )
        }

        func show(_ newOutput: BrewOutput) {
            output = newOutput
            update()
        }

        @objc private func widthMayHaveChanged() { update() }

        private func update() {
            let visible = scrollView.contentView.bounds
            guard visible.width > 0 else { return }
            // Follow the end, unless someone scrolled up to read.
            let isAtEnd = followsEnd && visible.maxY >= table.frame.height - table.rowHeight
            let columns = Int((visible.width - Self.margins) / Self.characterWidth)

            let dropped = rows.show(output, columns: columns)
            // This only asks for the rows on screen again.
            table.reloadData()

            if isAtEnd {
                table.scrollRowToVisible(rows.rows.count - 1)
            } else if dropped > 0 {
                // Rows went away at the top. Keep what someone is reading where it was.
                let top = max(0, visible.minY - CGFloat(dropped) * table.rowHeight)
                table.scroll(NSPoint(x: 0, y: top))
            }
        }

        func numberOfRows(in tableView: NSTableView) -> Int { rows.rows.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            let cell = tableView.makeView(withIdentifier: OutputCell.identifier, owner: nil) as? OutputCell
                ?? OutputCell(font: Self.font)
            cell.label.stringValue = rows.rows[row]
            return cell
        }
    }
}

private final class OutputCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("output")

    let label = NSTextField(labelWithString: "")

    init(font: NSFont) {
        super.init(frame: .zero)
        identifier = Self.identifier
        label.font = font
        label.textColor = Look.nsColor(\.secondText)
        label.lineBreakMode = .byClipping
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not used")
    }
}
