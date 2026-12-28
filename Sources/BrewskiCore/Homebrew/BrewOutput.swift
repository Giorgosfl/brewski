/// What a command has printed so far, or all of it once it has ended.
///
/// Colours and other terminal codes are gone, and a line that was rewritten in place, such as a
/// progress bar, only has its latest text. Copying this is cheap.
public struct BrewOutput: Sendable {
    /// The lines that won't change any more, oldest first.
    public internal(set) var lines: [String] = []
    /// The line being written right now. It can still grow or be rewritten. Always `nil` at the end.
    public internal(set) var unfinishedLine: String?
    /// How many of the oldest lines were let go to keep memory in check. Usually 0.
    public internal(set) var omittedLineCount = 0
    /// What was run to get this, as someone would type it. Empty for a job, which knows that itself.
    public internal(set) var commands: [String] = []
    /// Goes up whenever anything above changes.
    public internal(set) var revision = 0

    public init() {}

    public var isEmpty: Bool { lines.isEmpty && unfinishedLine == nil }

    public var lastLine: String? { unfinishedLine ?? lines.last }

    /// Everything kept, as one piece of text.
    public var text: String {
        (lines + [unfinishedLine].compactMap(\.self)).joined(separator: "\n")
    }
}
