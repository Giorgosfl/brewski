import AppKit
import BrewskiCore
import SwiftUI

/// The scrolling list itself. Only the rows on screen exist, and they are reused.
///
/// This is a table from AppKit because SwiftUI's `List` works out what moved whenever its items
/// change. With the full catalog, a search that reorders it froze the app for up to seconds.
/// Here a change only costs the rows on screen.
struct CatalogTable: NSViewRepresentable {
    /// Rows that belong together. The title is a row of its own.
    struct Section: Equatable {
        var title: String?
        let items: [CatalogItem]
        /// When these rows are for something else than the rest of the table.
        var purpose: CatalogRow.Purpose?

        /// How many rows it takes, title included.
        var rowCount: Int { items.count + (title == nil ? 0 : 1) }
    }

    /// Where to scroll to when the items change.
    enum Place: Equatable {
        /// To the top, where the best matches of a new search are. But if the number is another
        /// one, the catalog itself was refreshed, and what someone is reading stays where it is.
        case startsOver(unlessChanged: Int)
        case stays
    }

    let sections: [Section]
    let lookAlikes: Set<CatalogItem.ID>
    /// To mark what is installed. `nil` while that isn't known.
    let installed: InstalledContents?
    var purpose = CatalogRow.Purpose.browse
    /// Rows look up here what is happening to their item, and update by themselves when it changes.
    let changes: Changes
    let place: Place
    @Binding var selection: CatalogItem.ID?

    func makeCoordinator() -> Coordinator {
        sections.contains { $0.title != nil }
            ? TitledCoordinator(selection: $selection, changes: changes)
            : Coordinator(selection: $selection, changes: changes)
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
        table.floatsGroupRows = false
        table.setAccessibilityLabel("Apps and command-line tools")
        table.dataSource = context.coordinator
        table.delegate = context.coordinator

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        context.coordinator.watchSize(of: scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.selection = $selection
        context.coordinator.show(self)
    }

    class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        let table = NSTableView()
        var selection: Binding<CatalogItem.ID?>

        private let changes: Changes
        private var sections: [Section] = []
        private var lookAlikes: Set<CatalogItem.ID> = []
        private var installed: InstalledContents?
        private var purpose = CatalogRow.Purpose.browse
        private var place = Place.startsOver(unlessChanged: 0)
        /// The table also reports selections made from code. Those aren't the person's choice.
        private var isUpdating = false
        /// The last selection that was visible, whoever made it.
        private var shownSelection: CatalogItem.ID?
        private var isRevealPending = false

        init(selection: Binding<CatalogItem.ID?>, changes: Changes) {
            self.selection = selection
            self.changes = changes
        }

        func show(_ new: CatalogTable) {
            isUpdating = true
            defer { isUpdating = false }

            let marksChanged = new.lookAlikes != lookAlikes || new.installed != installed
            lookAlikes = new.lookAlikes
            installed = new.installed
            purpose = new.purpose
            // Quick when nothing changed, because both are then the same arrays in memory.
            if new.sections != sections {
                let isNewSearch = new.place != .stays && new.place == place
                let top = isNewSearch ? nil : topRow
                sections = new.sections
                // Only now: a refreshed catalog has its new number before its items get here.
                place = new.place
                table.reloadData()
                scroll(to: top)
            } else if marksChanged {
                updateRows()
            }
            showSelection()
        }

        /// Only the rows that exist. The others are made with the right marks when they are needed.
        private func updateRows() {
            table.enumerateAvailableRowViews { rowView, row in
                guard let content = self.content(at: row), let cell = rowView.view(atColumn: 0) as? CatalogCell else { return }
                cell.content = content
            }
        }

        // MARK: Rows

        /// `nil` for a title.
        private func item(at row: Int) -> CatalogItem? { entry(at: row)?.item }

        private func entry(at row: Int) -> (item: CatalogItem, section: Section)? {
            var index = row
            for section in sections {
                if index < section.rowCount {
                    if section.title != nil { index -= 1 }
                    return section.items.indices.contains(index) ? (section.items[index], section) : nil
                }
                index -= section.rowCount
            }
            return nil
        }

        func title(at row: Int) -> String? {
            var first = 0
            for section in sections {
                if row == first, let title = section.title { return title }
                first += section.rowCount
            }
            return nil
        }

        private func row(of id: CatalogItem.ID) -> Int? {
            var first = 0
            for section in sections {
                if let index = section.items.firstIndex(where: { $0.id == id }) {
                    return first + index + (section.title == nil ? 0 : 1)
                }
                first += section.rowCount
            }
            return nil
        }

        /// The item at the top of the window, and how far it is scrolled out of view.
        private var topRow: (id: CatalogItem.ID, offset: CGFloat)? {
            let top = table.visibleRect.minY
            var row = table.row(at: NSPoint(x: 0, y: top))
            guard top > 0, row >= 0 else { return nil }
            if title(at: row) != nil { row += 1 }
            guard let item = item(at: row) else { return nil }
            return (item.id, top - table.rect(ofRow: row).minY)
        }

        private func scroll(to place: (id: CatalogItem.ID, offset: CGFloat)?) {
            var top: CGFloat = 0
            if let place, let row = row(of: place.id) {
                top = table.rect(ofRow: row).minY + place.offset
            }
            table.scroll(NSPoint(x: 0, y: top))
        }

        private func showSelection() {
            let id = selection.wrappedValue
            if id == nil { shownSelection = nil }
            let selected = table.selectedRow
            if selected >= 0, let item = item(at: selected), item.id == id { return }
            // The selected item can be missing here. The section then closes its details.
            if let id, let row = row(of: id) {
                table.selectRowIndexes([row], byExtendingSelection: false)
                // Not when it only got lost for a moment because the items changed: then someone may
                // have scrolled away from it on purpose.
                if id != shownSelection {
                    shownSelection = id
                    isRevealPending = true
                    revealSelection()
                }
            } else if selected >= 0 {
                table.deselectAll(nil)
            }
        }

        /// Scrolls to what was selected from elsewhere, and puts it in the middle. A table that is new has
        /// no size yet, and then this waits until it does.
        @objc private func revealSelection() {
            guard isRevealPending else { return }
            let row = table.selectedRow
            guard row >= 0 else {
                isRevealPending = false
                return
            }
            let visible = table.visibleRect
            guard visible.height >= CatalogRow.height else { return }
            isRevealPending = false
            let place = table.rect(ofRow: row)
            guard !visible.contains(place) else { return }
            let end = table.rect(ofRow: table.numberOfRows - 1).maxY
            table.scroll(NSPoint(x: 0, y: max(0, min(end - visible.height, place.midY - visible.height / 2))))
        }

        /// Calls back whenever the part of the list that can be seen gets another size.
        func watchSize(of scrollView: NSScrollView) {
            scrollView.contentView.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(revealSelection), name: NSView.frameDidChangeNotification,
                object: scrollView.contentView)
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            sections.reduce(0) { $0 + $1.rowCount }
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let content = content(at: row) else { return title(at: row).map(TitleCell.init) }
            if let cell = tableView.makeView(withIdentifier: CatalogCell.identifier, owner: nil) as? CatalogCell {
                cell.content = content
                return cell
            }
            return CatalogCell(content)
        }

        /// `nil` for a title.
        private func content(at row: Int) -> CatalogCell.Content? {
            guard let (item, section) = entry(at: row) else { return nil }
            return CatalogCell.Content(
                item: item,
                showsToken: lookAlikes.contains(item.id),
                installed: installed?.item(item.id),
                purpose: section.purpose ?? purpose,
                changes: changes
            )
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isUpdating else { return }
            let row = table.selectedRow
            shownSelection = row >= 0 ? item(at: row)?.id : nil
            selection.wrappedValue = shownSelection
        }
    }

    /// Titles have another height. Apart, because a table that can ask for heights asks for the
    /// height of every row, and Browse has thousands that are all the same.
    final class TitledCoordinator: Coordinator {
        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            title(at: row) == nil ? CatalogRow.height : 32
        }

        func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
            title(at: row) != nil
        }

        func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
            title(at: row) == nil
        }
    }
}

/// The title above a group of rows.
private final class TitleCell: NSTableCellView {
    init(_ title: String) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.preferredFont(forTextStyle: .subheadline).pointSize, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not used")
    }
}

/// Puts a `CatalogRow` in the table, in the right colours for a selected row.
private final class CatalogCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("item")

    var content: Content {
        didSet { update() }
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            if backgroundStyle != oldValue { update() }
        }
    }

    private let host: NSHostingView<Content>

    init(_ content: Content) {
        self.content = content
        host = NSHostingView(rootView: content)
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

    private func update() {
        var content = content
        content.isHighlighted = backgroundStyle == .emphasized
        host.rootView = content
    }

    struct Content: View {
        let item: CatalogItem
        let showsToken: Bool
        let installed: InstalledItem?
        let purpose: CatalogRow.Purpose
        let changes: Changes
        var isHighlighted = false

        var body: some View {
            CatalogRow(
                item: item,
                showsToken: showsToken,
                installed: installed,
                purpose: purpose,
                changes: changes
            )
                .environment(\.backgroundProminence, isHighlighted ? .increased : .standard)
        }
    }
}
