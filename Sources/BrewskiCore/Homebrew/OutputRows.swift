/// Output cut into rows that fit a window, for a list where every row is equally high.
/// Only looks at what is new, so following a long output stays cheap.
public struct OutputRows: Sendable {
    public private(set) var rows: [String] = []

    /// For each row, the number of its line, counted from the very first line of the output.
    private var lineNumbers: [Int] = []
    private var columns = 0
    private var nextLine = 0
    private var unfinishedRowCount = 0

    public init() {}

    /// Returns how many rows disappeared from the top because the output let go of its oldest lines.
    @discardableResult
    public mutating func show(_ output: BrewOutput, columns newColumns: Int) -> Int {
        let newColumns = max(newColumns, 10)
        let end = output.omittedLineCount + output.lines.count
        // Another width, or not the output shown before.
        if newColumns != columns || end < nextLine {
            self = OutputRows()
            columns = newColumns
        }

        let dropped = lineNumbers.firstIndex { $0 >= output.omittedLineCount } ?? lineNumbers.count
        rows.removeLast(unfinishedRowCount)
        lineNumbers.removeLast(unfinishedRowCount)
        rows.removeFirst(min(dropped, rows.count))
        lineNumbers.removeFirst(min(dropped, lineNumbers.count))

        for number in max(nextLine, output.omittedLineCount)..<max(nextLine, end) {
            append(output.lines[number - output.omittedLineCount], number: number)
        }
        nextLine = end

        let count = rows.count
        if let line = output.unfinishedLine { append(line, number: end) }
        unfinishedRowCount = rows.count - count
        return dropped
    }

    private mutating func append(_ line: String, number: Int) {
        for row in Self.split(line, columns: columns) {
            rows.append(row)
            lineNumbers.append(number)
        }
    }

    /// Breaks after a space where possible.
    static func split(_ line: String, columns: Int) -> [String] {
        // Most lines fit, and this check is quick.
        if line.utf8.count <= columns, !line.utf8.contains(9) { return [line] }

        var rows: [String] = []
        var row = ""
        var width = 0
        // Where the row could be broken, and how much of `width` comes before it.
        var lastBreak: (index: String.Index, width: Int)?
        for character in line {
            let isTab = character == "\t"
            let characterWidth = isTab ? 4 : Self.width(of: character)
            if width + characterWidth > columns {
                if let place = lastBreak, character != " " {
                    rows.append(String(row[..<place.index]))
                    row = String(row[place.index...])
                    width -= place.width
                } else {
                    rows.append(row)
                    row = ""
                    width = 0
                }
                lastBreak = nil
            }
            row += isTab ? "    " : String(character)
            width += characterWidth
            if isTab || character == " " { lastBreak = (row.endIndex, width) }
        }
        rows.append(row)
        return rows
    }

    /// Emoji and Asian characters take the room of two letters.
    private static func width(of character: Character) -> Int {
        guard let scalar = character.unicodeScalars.first, scalar.value >= 0x1100 else { return 1 }
        return scalar.value >= 0x2E80 || scalar.properties.isEmojiPresentation ? 2 : 1
    }
}
