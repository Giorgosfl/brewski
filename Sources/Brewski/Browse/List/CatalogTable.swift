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
    /// For letters beside the list.
    var link: ListLink?
    /// `false` while something else lies over it. It then keeps its place, but gets no keys.
    var isActive = true
    /// What a click or Return does. Without it, choosing a row is all there is.
    var open: ((CatalogItem.ID) -> Void)?

    func makeCoordinator() -> Coordinator {
        sections.contains { $0.title != nil }
            ? TitledCoordinator(selection: $selection, changes: changes)
            : Coordinator(selection: $selection, changes: changes)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let table = context.coordinator.table
        table.addTableColumn(NSTableColumn(identifier: CatalogCell.identifier))
        table.headerView = nil
        table.style = .plain
        table.rowHeight = CatalogRow.height
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.floatsGroupRows = false
        table.setAccessibilityLabel("Apps and command-line tools")
        table.focusRingType = .none
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.action = #selector(Coordinator.clicked)
        table.returnPressed = { [coordinator = context.coordinator] in coordinator.openSelected() }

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
        if scrollView.isHidden == isActive {
            let hadFocus = scrollView.window?.firstResponder === context.coordinator.table
            scrollView.isHidden = !isActive
            context.coordinator.keepFocus(isActive: isActive, hadFocus: hadFocus)
        }
    }

    class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        let table = KeyTable()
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
        private var open: ((CatalogItem.ID) -> Void)?
        private var link: ListLink?
        private var hadFocus = false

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
            open = new.open
            if link !== new.link {
                link = new.link
                link?.scrollTo = { [weak self] in self?.scroll(to: $0) }
                link?.takeFocus = { [weak self] in self?.takeFocus() }
            }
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
            tellLetter()
        }

        // MARK: Opening

        /// Only a click in a row itself: one on a button in it is for the button.
        @objc func clicked() {
            guard let open, table.clickedRow >= 0, let item = item(at: table.clickedRow) else { return }
            open(item.id)
        }

        func openSelected() -> Bool {
            guard let open, table.selectedRow >= 0, let item = item(at: table.selectedRow) else { return false }
            open(item.id)
            return true
        }

        /// From the search box. Starts at the first row, unless something was chosen already.
        private func takeFocus() {
            guard table.numberOfRows > 0, table.enclosingScrollView?.isHidden == false else { return }
            table.window?.makeFirstResponder(table)
            if table.selectedRow < 0 {
                table.selectRowIndexes([0], byExtendingSelection: false)
                table.scrollRowToVisible(0)
            }
        }

        /// The arrow keys work again right after going back.
        func keepFocus(isActive: Bool, hadFocus: Bool) {
            if isActive {
                // Not when it comes back because of what is being typed in the search box.
                if self.hadFocus, !(table.window?.firstResponder is NSText) { table.window?.makeFirstResponder(table) }
                self.hadFocus = false
            } else {
                self.hadFocus = hadFocus || self.hadFocus
                // Or macOS hands it to the search box, as if someone wants to type there.
                if hadFocus { table.window?.makeFirstResponder(nil) }
            }
        }

        // MARK: Letters

        private func scroll(to letter: Character) {
            guard let wanted = ListLink.letters.firstIndex(of: letter) else { return }
            let items = sections.flatMap(\.items)
            // Not every letter has something. Then the one after it.
            let row = items.firstIndex { (ListLink.letters.firstIndex(of: ListLink.letter(of: $0)) ?? 0) >= wanted }
            guard let row else { return }
            table.scroll(NSPoint(x: 0, y: table.rect(ofRow: row).minY))
        }

        private func tellLetter() {
            guard let link else { return }
            let row = table.row(at: NSPoint(x: 0, y: max(0, top + 1)))
            let letter = row >= 0 ? item(at: row).map(ListLink.letter) : nil
            let taken = (table.enclosingScrollView?.frame.width ?? 0) - (table.enclosingScrollView?.contentView.frame.width ?? 0)
            // Not in the middle of an update of the views around it.
            Task { link.show(letter, scrollerWidth: max(0, taken)) }
        }

        @objc private func scrolled() { tellLetter() }

        /// Typing a few letters goes to the first name that starts with them.
        func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int) -> String? {
            item(at: row)?.displayName
        }

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            let identifier = NSUserInterfaceItemIdentifier("row")
            if let view = tableView.makeView(withIdentifier: identifier, owner: nil) as? CatalogRowView { return view }
            let view = CatalogRowView()
            view.identifier = identifier
            return view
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

        /// How far it is scrolled. Not from `visibleRect`: that is empty while a page lies over the list.
        private var top: CGFloat { table.enclosingScrollView?.contentView.bounds.minY ?? 0 }

        /// The item at the top of the window, and how far it is scrolled out of view.
        private var topRow: (id: CatalogItem.ID, offset: CGFloat)? {
            let top = top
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
            NotificationCenter.default.addObserver(
                self, selector: #selector(scrolled), name: NSView.frameDidChangeNotification,
                object: scrollView.contentView)
            scrollView.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(
                self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification,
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
                changes: changes,
                open: open.map { open in { open(item.id) } }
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

/// A table that opens its row with Return.
final class KeyTable: NSTableView {
    var returnPressed: (() -> Bool)?

    override func keyDown(with event: NSEvent) {
        // Return, and Enter on a number pad.
        if [36, 76].contains(event.keyCode), returnPressed?() == true { return }
        super.keyDown(with: event)
    }
}

/// The colour behind a row that is selected or under the pointer.
private final class CatalogRowView: NSTableRowView {
    private var isUnderPointer = false {
        didSet { if isUnderPointer != oldValue { needsDisplay = true } }
    }

    // Text keeps its own colours: they read on this one too.
    override var isEmphasized: Bool {
        get { false }
        set { needsDisplay = true }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        // A row can come under a pointer that stands still, and also leave it, while scrolling.
        if let window, !isGroupRowStyle {
            isUnderPointer = visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) && window.isKeyWindow
        }
    }

    override func mouseEntered(with event: NSEvent) { isUnderPointer = !isGroupRowStyle }
    override func mouseExited(with event: NSEvent) { isUnderPointer = false }

    override func prepareForReuse() {
        super.prepareForReuse()
        isUnderPointer = false
    }

    override func drawBackground(in dirtyRect: NSRect) {
        guard isUnderPointer, !isSelected else { return }
        fill(Look.nsColor(\.fill))
    }

    override func drawSelection(in dirtyRect: NSRect) { fill(Look.nsColor(\.selection)) }

    private func fill(_ color: NSColor) {
        color.setFill()
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
        shape.fill()
        // Only there with Increase Contrast.
        guard isSelected else { return }
        Look.nsColor(\.outline).setStroke()
        shape.stroke()
    }
}

/// The title above a group of rows.
final class TitleCell: NSTableCellView {
    init(_ title: String) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.preferredFont(forTextStyle: .subheadline).pointSize, weight: .semibold)
        label.textColor = Look.nsColor(\.secondText)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: CatalogRow.inset),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not used")
    }
}

/// Puts a `CatalogRow` in the table.
private final class CatalogCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("item")

    var content: Content {
        didSet { update() }
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        // The row never gets a dark background, so nothing has to turn white.
        get { .normal }
        set {}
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

    private func update() { host.rootView = content }

    struct Content: View {
        let item: CatalogItem
        let showsToken: Bool
        let installed: InstalledItem?
        let purpose: CatalogRow.Purpose
        let changes: Changes
        let open: (() -> Void)?

        var body: some View {
            CatalogRow(
                item: item,
                showsToken: showsToken,
                installed: installed,
                purpose: purpose,
                changes: changes,
                open: open
            )
        }
    }
}
