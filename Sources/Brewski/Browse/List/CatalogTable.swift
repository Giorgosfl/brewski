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
        /// Beside the title, for example how many there are.
        var note: String?
        /// What isn't the row of an item, between the title and the items.
        var blocks: [TableBlock] = []
        var items: [CatalogItem] = []
        /// When these rows are for something else than the rest of the table.
        var purpose: CatalogRow.Purpose?

        /// How many rows it takes, title included.
        var rowCount: Int { items.count + firstItem }
        /// In which of its rows the items start.
        fileprivate var firstItem: Int { blocks.count + (title == nil ? 0 : 1) }
    }

    /// Where to scroll to when the items change.
    enum Place: Equatable {
        /// To the top, where the best matches of a new search are. But if the number is another
        /// one, the catalog itself was refreshed, and what someone is reading stays where it is.
        case startsOver(unlessChanged: Int)
        case stays
    }

    let sections: [Section]
    var lookAlikes: Set<CatalogItem.ID> = []
    /// To mark what is installed. `nil` while that isn't known.
    var installed: InstalledContents?
    var purpose = CatalogRow.Purpose.browse
    /// Rows look up here what is happening to their item, and update by themselves when it changes.
    let changes: Changes
    var place = Place.stays
    @Binding var selection: CatalogItem.ID?
    /// For letters beside the list.
    var link: ListLink?
    /// `false` while something else lies over it. It then keeps its place, but gets no keys.
    var isActive = true
    /// Whether the arrow keys go through the list as soon as it is there.
    var takesFocus = false
    var label = "Apps and command-line tools"
    /// What a click or Return does. Without it, choosing a row is all there is.
    var open: ((CatalogItem.ID) -> Void)?

    func makeCoordinator() -> Coordinator {
        purpose != .browse
            ? TitledCoordinator(selection: $selection, changes: changes)
            : Coordinator(selection: $selection, changes: changes)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let table = context.coordinator.table
        table.addTableColumn(NSTableColumn(identifier: CatalogCell.identifier))
        table.headerView = nil
        table.style = .plain
        table.rowHeight = purpose.height
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.floatsGroupRows = false
        table.setAccessibilityLabel(label)
        table.takesFocus = takesFocus && selection != nil
        table.focusRingType = .none
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.action = #selector(Coordinator.clicked)
        table.returnPressed = { [coordinator = context.coordinator] in coordinator.openSelected() }

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        // Otherwise a list that fits is wider than one that doesn't, and nothing is in line any more.
        if purpose != .browse { scrollView.autohidesScrollers = false }
        scrollView.drawsBackground = false
        context.coordinator.watchSize(of: scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.selection = $selection
        // Views in a table don't get this by themselves.
        context.coordinator.environment = context.environment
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
        var environment = EnvironmentValues()

        private let changes: Changes
        fileprivate private(set) var sections: [Section] = []
        private var lookAlikes: Set<CatalogItem.ID> = []
        private var installed: InstalledContents?
        fileprivate private(set) var purpose = CatalogRow.Purpose.browse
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
            } else {
                // Two blocks count as the same when they are about the same, whatever they say.
                sections = new.sections
                updateRows(marksChanged: marksChanged)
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
        private func updateRows(marksChanged: Bool) {
            guard marksChanged || sections.contains(where: { !$0.blocks.isEmpty }) else { return }
            table.enumerateAvailableRowViews { rowView, row in
                switch rowView.view(atColumn: 0) {
                case let cell as CatalogCell where marksChanged:
                    if let content = self.content(at: row) { cell.content = content }
                case let cell as BlockCell:
                    if case .block(let block) = self.entry(at: row) { cell.show(block, self.environment) }
                default: break
                }
            }
        }

        // MARK: Rows

        enum Entry {
            case title(String, note: String?)
            case block(TableBlock)
            case item(CatalogItem, Section, isLast: Bool)
        }

        /// `nil` for a title or a block.
        private func item(at row: Int) -> CatalogItem? {
            if case .item(let item, _, _) = entry(at: row) { item } else { nil }
        }

        func entry(at row: Int) -> Entry? {
            var index = row
            for section in sections {
                if index < section.rowCount {
                    if let title = section.title, index == 0 { return .title(title, note: section.note) }
                    let place = index - section.firstItem
                    if place < 0 { return .block(section.blocks[section.blocks.count + place]) }
                    return .item(section.items[place], section, isLast: place == section.items.count - 1)
                }
                index -= section.rowCount
            }
            return nil
        }

        private func row(of id: CatalogItem.ID) -> Int? {
            var first = 0
            for section in sections {
                if let index = section.items.firstIndex(where: { $0.id == id }) { return first + index + section.firstItem }
                first += section.rowCount
            }
            return nil
        }

        /// How far it is scrolled. Not from `visibleRect`: that is empty while a page lies over the list.
        private var top: CGFloat { table.enclosingScrollView?.contentView.bounds.minY ?? 0 }

        /// The item at the top of the window, and how far it is scrolled out of view.
        private var topRow: (id: CatalogItem.ID, offset: CGFloat)? {
            let top = top
            let first = table.row(at: NSPoint(x: 0, y: top))
            guard top > 0, first >= 0 else { return nil }
            // Titles and blocks can't be found back, so the first item after them.
            for row in first..<table.numberOfRows {
                if let item = item(at: row) { return (item.id, top - table.rect(ofRow: row).minY) }
            }
            return nil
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
            guard visible.height >= purpose.height else { return }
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
            switch entry(at: row) {
            case nil: return nil
            case .title(let title, let note): return TitleCell(title, note: note)
            case .block(let block):
                let cell = tableView.makeView(withIdentifier: BlockCell.identifier, owner: nil) as? BlockCell ?? BlockCell()
                cell.heightChanged = { [weak self] in self?.heightChanged(of: $0, to: $1) }
                cell.show(block, environment)
                return cell
            case .item:
                guard let content = content(at: row) else { return nil }
                if let cell = tableView.makeView(withIdentifier: CatalogCell.identifier, owner: nil) as? CatalogCell {
                    cell.content = content
                    return cell
                }
                return CatalogCell(content)
            }
        }

        /// Only the table with titles has rows of different heights.
        func heightChanged(of id: String, to height: CGFloat) {}

        /// `nil` for a title or a block.
        private func content(at row: Int) -> CatalogCell.Content? {
            guard case .item(let item, let section, let isLast) = entry(at: row) else { return nil }
            let purpose = section.purpose ?? purpose
            return CatalogCell.Content(
                item: item,
                showsToken: lookAlikes.contains(item.id) || (purpose != .browse && item.token.contains("/")),
                installed: installed?.item(item.id),
                contents: installed,
                purpose: purpose,
                hasLine: !isLast || purpose == .browse,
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

    /// For a list with titles, blocks and rows of different heights. Apart, because a table that can ask
    /// for heights asks for the height of every row, and Browse has thousands that are all the same.
    final class TitledCoordinator: Coordinator {
        /// As they were measured last.
        private var heights: [String: CGFloat] = [:]

        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            switch entry(at: row) {
            case .title: row == 0 ? 34 : 46
            case .block(let block): block.height ?? heights[block.id] ?? measure(block)
            case .item(_, let section, _): (section.purpose ?? purpose).height
            case nil: purpose.height
            }
        }

        /// Beforehand, so nothing jumps when it appears.
        private func measure(_ block: TableBlock) -> CGFloat {
            let width = table.enclosingScrollView?.contentView.bounds.width ?? 0
            guard width > 0 else { return 100 }
            let view = NSHostingController(rootView: BlockCell.Content(block: block, environment: environment, heightChanged: nil))
            let height = view.sizeThatFits(in: CGSize(width: width, height: 10_000)).height.rounded(.up)
            heights[block.id] = height
            return height
        }

        override func heightChanged(of id: String, to height: CGFloat) {
            guard height > 0, abs((heights[id] ?? 0) - height) > 0.5 else { return }
            heights[id] = height
            // Not in the middle of putting the rows in their place.
            Task { [self] in
                let rows = (0..<table.numberOfRows).filter { row in
                    if case .block(let block) = entry(at: row) { block.id == id } else { false }
                }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0
                    table.noteHeightOfRows(withIndexesChanged: IndexSet(rows))
                }
            }
        }

        private func isItem(_ row: Int) -> Bool { if case .item = entry(at: row) { true } else { false } }

        func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool { !isItem(row) }

        func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { isItem(row) }
    }
}

/// Something in a `CatalogTable` that isn't the row of an item, such as a card.
struct TableBlock: Equatable, Identifiable {
    let id: String
    /// `nil` if it has to be measured. With thousands of them, better not.
    let height: CGFloat?
    let content: AnyView

    init(_ id: String, height: CGFloat? = nil, @ViewBuilder content: () -> some View) {
        self.id = id
        self.height = height
        self.content = AnyView(content())
    }

    /// Whether they are about the same. What is in them can still differ.
    static func == (one: TableBlock, other: TableBlock) -> Bool { one.id == other.id && one.height == other.height }
}

/// A table that opens its row with Return.
final class KeyTable: NSTableView {
    var returnPressed: (() -> Bool)?
    /// Whether the keyboard is for this table as soon as it is on screen.
    var takesFocus = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard takesFocus, window != nil else { return }
        takesFocus = false
        // Later, because whatever was here before is still going away.
        Task { window?.makeFirstResponder(self) }
    }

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
private final class TitleCell: NSTableCellView {
    init(_ title: String, note: String?) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 15, weight: .bold)
        label.textColor = Look.nsColor(\.text)
        // Not as `textField`: a table gives those in its titles a small font of its own.
        let second = NSTextField(labelWithString: note ?? "")
        second.font = .systemFont(ofSize: 13)
        second.textColor = Look.nsColor(\.thirdText)
        second.lineBreakMode = .byTruncatingTail
        second.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [label, second] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: CatalogRow.inset),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            second.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 6),
            second.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -CatalogRow.inset),
            second.firstBaselineAnchor.constraint(equalTo: label.firstBaselineAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not used")
    }
}

/// Puts a `TableBlock` in the table, and says how high it is.
private final class BlockCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("block")

    var heightChanged: ((String, CGFloat) -> Void)?
    private let host = NSHostingView<Content?>(rootView: nil)

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not used")
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        get { .normal }
        set {}
    }

    func show(_ block: TableBlock, _ environment: EnvironmentValues) {
        host.rootView = Content(block: block, environment: environment) { [weak self] in self?.heightChanged?($0, $1) }
    }

    struct Content: View {
        let block: TableBlock
        let environment: EnvironmentValues
        let heightChanged: ((String, CGFloat) -> Void)?

        var body: some View {
            Group {
                if let height = block.height {
                    block.content.frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
                } else {
                    block.content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heightChanged?(block.id, $0) }
                        .frame(maxHeight: heightChanged == nil ? nil : .infinity, alignment: .top)
                }
            }
            // A cell is reused, and what was open in one block isn't in the next.
            .id(block.id)
            .padding(.horizontal, CatalogRow.inset)
            .foregroundStyle(Look.text)
            .environment(\.self, environment)
        }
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
        let contents: InstalledContents?
        let purpose: CatalogRow.Purpose
        let hasLine: Bool
        let changes: Changes
        let open: (() -> Void)?

        var body: some View {
            CatalogRow(
                item: item,
                showsToken: showsToken,
                installed: installed,
                contents: contents,
                purpose: purpose,
                hasLine: hasLine,
                changes: changes,
                open: open
            )
        }
    }
}
