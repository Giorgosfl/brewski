import AppKit
import BrewskiCore
import SwiftUI

/// The scrolling list itself. Only the rows on screen exist, and they are reused.
///
/// This is a table from AppKit because SwiftUI's `List` works out what moved whenever its items
/// change. With the full catalog, a search that reorders it froze the app for up to seconds.
/// Here a change only costs the rows on screen.
struct CatalogTable: NSViewRepresentable {
    let items: [CatalogItem]
    /// `CatalogStore.revision`, to tell a refreshed catalog from a new search.
    let revision: Int
    @Binding var selection: CatalogItem.ID?

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let table = context.coordinator.table
        table.addTableColumn(NSTableColumn(identifier: CatalogCell.identifier))
        table.headerView = nil
        table.style = .inset
        table.rowHeight = CatalogRow.height
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.setAccessibilityLabel("Apps and command-line tools")
        table.dataSource = context.coordinator
        table.delegate = context.coordinator

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.selection = $selection
        context.coordinator.show(items, revision: revision)
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        let table = NSTableView()
        var selection: Binding<CatalogItem.ID?>

        private var items: [CatalogItem] = []
        private var revision = 0
        /// The table also reports selections made from code. Those aren't the person's choice.
        private var isUpdating = false

        init(selection: Binding<CatalogItem.ID?>) {
            self.selection = selection
        }

        func show(_ newItems: [CatalogItem], revision newRevision: Int) {
            isUpdating = true
            defer { isUpdating = false }

            // Quick when nothing changed, because both are then the same array in memory.
            if newItems != items {
                // A refreshed catalog shouldn't move what someone is reading. A new search starts
                // at the top, where its best matches are.
                let place = newRevision == revision ? nil : topRow
                items = newItems
                revision = newRevision
                table.reloadData()
                scroll(to: place)
            }
            showSelection()
        }

        /// The item at the top of the window, and how far it is scrolled out of view.
        private var topRow: (id: CatalogItem.ID, offset: CGFloat)? {
            let top = table.visibleRect.minY
            let row = table.row(at: NSPoint(x: 0, y: top))
            guard top > 0, items.indices.contains(row) else { return nil }
            return (items[row].id, top - table.rect(ofRow: row).minY)
        }

        private func scroll(to place: (id: CatalogItem.ID, offset: CGFloat)?) {
            var top: CGFloat = 0
            if let place, let row = items.firstIndex(where: { $0.id == place.id }) {
                top = table.rect(ofRow: row).minY + place.offset
            }
            table.scroll(NSPoint(x: 0, y: top))
        }

        private func showSelection() {
            let id = selection.wrappedValue
            let selected = table.selectedRow
            if items.indices.contains(selected), items[selected].id == id { return }
            // The selected item can be missing from the results. It then stays open in the details.
            if let id, let row = items.firstIndex(where: { $0.id == id }) {
                table.selectRowIndexes([row], byExtendingSelection: false)
            } else if selected >= 0 {
                table.deselectAll(nil)
            }
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            items.count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            let item = items[row]
            if let cell = tableView.makeView(withIdentifier: CatalogCell.identifier, owner: nil) as? CatalogCell {
                cell.item = item
                return cell
            }
            return CatalogCell(item: item)
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isUpdating else { return }
            let row = table.selectedRow
            selection.wrappedValue = items.indices.contains(row) ? items[row].id : nil
        }
    }
}

/// Puts a `CatalogRow` in the table, in the right colours for a selected row.
private final class CatalogCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("item")

    var item: CatalogItem {
        didSet { host.rootView = content }
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            if backgroundStyle != oldValue { host.rootView = content }
        }
    }

    private let host: NSHostingView<Content>

    init(item: CatalogItem) {
        self.item = item
        host = NSHostingView(rootView: Content(item: item, isHighlighted: false))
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

    private var content: Content {
        Content(item: item, isHighlighted: backgroundStyle == .emphasized)
    }

    struct Content: View {
        let item: CatalogItem
        let isHighlighted: Bool

        var body: some View {
            CatalogRow(item: item)
                .environment(\.backgroundProminence, isHighlighted ? .increased : .standard)
        }
    }
}
