import AppKit
import SwiftUI

/// The search field of macOS without its own box, for on glass. Keeps what people know from it: the
/// button to empty it, Escape, and that VoiceOver calls it a search field.
struct SearchField: NSViewRepresentable {
    @Binding var text: String
    @Binding var isActive: Bool
    let requests: Int
    let goOn: () -> Void

    func makeNSView(context: Context) -> NSSearchField {
        let field = ActiveSearchField()
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        // Without its box, macOS puts the text over it. `SearchCapsule` has one instead.
        (field.cell as? NSSearchFieldCell)?.searchButtonCell = nil
        field.font = .systemFont(ofSize: 13.5)
        field.textColor = Look.nsColor(\.text)
        field.placeholderAttributedString = NSAttributedString(
            string: "Name or what it does",
            attributes: [.foregroundColor: Look.nsColor(\.secondText), .font: NSFont.systemFont(ofSize: 13.5)])
        field.setAccessibilityLabel("Search")
        field.cell?.setAccessibilityLabel("Search")
        field.delegate = context.coordinator
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.activeChanged = { [coordinator = context.coordinator, weak field] in coordinator.checkActive(field) }
        context.coordinator.latestRequest = requests
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.field = self
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.latestRequest != requests {
            context.coordinator.latestRequest = requests
            field.window?.makeFirstResponder(field)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var field: SearchField
        var latestRequest = 0

        init(_ field: SearchField) { self.field = field }

        func controlTextDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSSearchField else { return }
            field.text = view.stringValue
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            checkActive(notification.object as? NSSearchField)
        }

        /// A moment later, because it can be in the middle of changing, or of an update of the view.
        func checkActive(_ view: NSSearchField?) {
            Task { field.isActive = view?.currentEditor() != nil }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown), #selector(NSResponder.insertNewline):
                field.goOn()
                return true
            case #selector(NSResponder.cancelOperation) where field.text.isEmpty:
                control.window?.makeFirstResponder(nil)
                return true
            case #selector(NSResponder.cancelOperation):
                control.stringValue = ""
                field.text = ""
                return true
            default:
                return false
            }
        }
    }
}

/// Says when it becomes active, which the delegate only hears at the first letter.
private final class ActiveSearchField: NSSearchField {
    var activeChanged: (() -> Void)?
    /// A new window gives the keyboard to the first thing that takes text. Looking around comes first
    /// here, so not before the window is there.
    private var isReady = false

    override var acceptsFirstResponder: Bool { isReady && super.acceptsFirstResponder }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        Task {
            while window?.isVisible == false { try? await Task.sleep(for: .milliseconds(100)) }
            try? await Task.sleep(for: .milliseconds(100))
            isReady = true
        }
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { activeChanged?() }
        return became
    }
}
