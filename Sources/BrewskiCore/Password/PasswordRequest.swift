import Foundation

/// A running job needs the password now, and waits until it gets one or is cancelled.
public struct PasswordRequest: Identifiable, Hashable, Sendable {
    public let id = UUID()
    /// The one before was wrong.
    public let isRetry: Bool
    /// It was right before, and is needed again for something else in the same job.
    public let isAnotherStep: Bool
    /// What macOS wants to know, if that isn't simply the password. For example the code of a smart card.
    ///
    /// Whatever calls `sudo` can choose these words, so only show them as a quote.
    public let question: String?

    init(isRetry: Bool, isAnotherStep: Bool = false, question: String) {
        self.isRetry = isRetry
        self.isAnotherStep = isAnotherStep
        // What it says by itself, and what macOS makes of it: "Password:" or "anna's Password: ".
        let isUsual = question.wholeMatch(of: /\s*(\S+ )?[Pp]assword( for \S+)?:?\s*/) != nil
        let readable = question.unicodeScalars.filter { !$0.properties.isDefaultIgnorableCodePoint && $0.properties.generalCategory != .control }
        let text = String(String.UnicodeScalarView(readable)).trimmingCharacters(in: .whitespacesAndNewlines)
        self.question = isUsual || text.isEmpty ? nil : String(text.prefix(120))
    }
}
