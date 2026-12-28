import AppKit
import BrewskiCore
import SwiftUI

/// Asks for the password of this Mac when a running job needs it, and only then. `queue` says when.
///
/// Not a SwiftUI sheet, because this has to come on top of a question that is already open, and has to
/// show up when the window is closed too.
@MainActor final class PasswordBox {
    private struct Shown {
        let job: BrewJob
        let box: NSWindow
        /// The window it hangs from, if that was there.
        let parent: NSWindow?
        let attention: Int
    }

    private let queue: BrewQueue
    private var shown: Shown?

    init(queue: BrewQueue) {
        self.queue = queue
        queue.whenPasswordRequestChanges { [weak self] in self?.update(for: $0) }
    }

    private func update(for job: BrewJob) {
        if let request = job.passwordRequest {
            hide()
            show(request, of: job)
        } else if shown?.job === job {
            hide()
        }
    }

    private func show(_ request: PasswordRequest, of job: BrewJob) {
        let view = PasswordView(words: request.words(for: job.title, user: NSFullUserName()), mark: SheetMark(job, badge: "lock")) { secret in
            job.answer(request.id, with: secret)
        } cancel: { [queue] in
            queue.cancel(job)
        }
        let content = NSHostingController(rootView: view)
        // A sheet has no title bar, so don't leave room for one.
        content.safeAreaRegions = []
        let box = NSWindow(contentViewController: content)
        box.styleMask = [.titled]
        // It sizes itself before it knows how wide it is, and then text that needs more lines gets squeezed.
        box.setContentSize(content.sizeThatFits(in: NSSize(width: PasswordView.width, height: 2000)))
        box.title = "Brewski"
        box.isReleasedWhenClosed = false
        // Quitting has its own question about what is still running.
        box.preventsApplicationTerminationWhenModal = false

        let parent = NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("main") == true && ($0.isVisible || $0.isMiniaturized) }
        if let parent {
            if parent.isMiniaturized { parent.deminiaturize(nil) }
            // Critical: at once, also if there is a question in front of the window.
            parent.beginCriticalSheet(box)
        } else {
            box.center()
            box.makeKeyAndOrderFront(nil)
        }
        // Someone may be typing in another app, so don't come to the front. That could catch half a sentence.
        shown = Shown(job: job, box: box, parent: parent, attention: NSApp.requestUserAttention(.criticalRequest))
    }

    private func hide() {
        guard let shown else { return }
        self.shown = nil
        NSApp.cancelUserAttentionRequest(shown.attention)
        if let parent = shown.parent { parent.endSheet(shown.box) }
        shown.box.orderOut(nil)
        // Nothing of the field stays around for longer than needed.
        shown.box.contentViewController = nil
        shown.box.close()
    }
}

private struct PasswordView: View {
    static let width: CGFloat = 480

    let words: PasswordRequest.Words
    let mark: SheetMark
    let answer: (Secret) -> Void
    let cancel: () -> Void

    @ViewState private var field = PasswordField.Reference()
    @ViewState private var isEmpty = true

    var body: some View {
        ConfirmationSheet(
            mark: mark, title: words.title, subtitle: Text(words.explanation), note: words.cancelling, width: Self.width,
            action: action, cancel: cancel
        ) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    SheetLabel(title: words.label).accessibilityHidden(true)
                    PasswordField(label: words.label, placeholder: words.hint == nil ? nil : "Password", reference: field, isEmpty: $isEmpty, submit: submit)
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background { frame.fill(Look.background) }
                        .overlay { frame.strokeBorder(ringColor, lineWidth: 1.5) }
                        .background { frame.inset(by: -3).fill(ringColor.opacity(0.28)) }
                    if let problem = words.problem {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.octagon").accessibilityHidden(true)
                            Text(problem).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Look.bad)
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    SheetLine(symbol: "lock", text: words.promise)
                    if let hint = words.hint { SheetLine(text: hint) }
                }
            }
        }
        .onAppear {
            if let problem = words.problem { AccessibilityNotification.Announcement(problem).post() }
        }
    }

    private var action: ConfirmationAction { .confirm("Continue", isEmpty ? nil : { submit() }) }

    private func submit() {
        guard let secret = field.take() else { return }
        answer(secret)
    }

    private let frame = RoundedRectangle(cornerRadius: Look.Corner.field)

    /// Always there: nothing else in the box takes what is typed.
    private var ringColor: Color { words.problem == nil ? Look.link : Look.bad }
}

/// The field that is typed in. Not `SecureField`, which keeps what is typed as text in the state of the
/// view. Here it is only in the field itself, until `take()`.
private struct PasswordField: NSViewRepresentable {
    @MainActor final class Reference {
        fileprivate weak var field: NSSecureTextField?

        /// What was typed, once. Empties the field.
        func take() -> Secret? {
            guard let field, !field.stringValue.isEmpty else { return nil }
            let secret = Secret(field.stringValue)
            field.stringValue = ""
            field.sendAction(#selector(Coordinator.changed), to: field.delegate)
            // Far too long, or with a line ending in it. Nobody's password is like that.
            if secret == nil { NSSound.beep() }
            return secret
        }
    }

    /// Has the cursor from the start, so nothing that is typed gets lost.
    private final class Field: NSSecureTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.initialFirstResponder = self
            window?.makeFirstResponder(self)
        }
    }

    let label: String
    let placeholder: String?
    let reference: Reference
    @Binding var isEmpty: Bool
    let submit: () -> Void

    func makeNSView(context: Context) -> NSSecureTextField {
        let field = Field()
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.pressedReturn)
        field.cell?.sendsActionOnEndEditing = false
        // This isn't for a website, so don't offer to look it up or to save it.
        field.contentType = nil
        field.isAutomaticTextCompletionEnabled = false
        field.setAccessibilityLabel(label)
        // What is around it is drawn by `PasswordView`.
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 15)
        field.placeholderString = placeholder
        reference.field = field
        return field
    }

    func updateNSView(_ field: NSSecureTextField, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PasswordField

        init(_ parent: PasswordField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) { changed() }

        @objc func changed() { parent.isEmpty = parent.reference.field?.stringValue.isEmpty ?? true }

        @objc func pressedReturn() { parent.submit() }
    }
}

extension SheetMark {
    /// What a job is about.
    fileprivate init(_ job: BrewJob, badge: String) {
        if let id = job.item {
            self.init(CatalogItem(kind: id.kind, token: id.token, displayName: JobTitle(job.title).name ?? id.token), badge: badge)
        } else {
            self.init(symbol: badge)
        }
    }
}
