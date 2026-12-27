/// Turns the bytes a command prints, cut up in any way, into lines of text.
///
/// Works on bytes and only makes text of whole lines, so it doesn't matter where a read ends:
/// in the middle of a line, a character or a colour code.
struct OutputAssembler {
    struct Limits {
        /// The oldest lines go when there are more than this, or more text than this.
        var lines = 10_000
        var bytes = 2_000_000
        /// A longer line is continued on the next one.
        var bytesPerLine = 4_096
    }

    private enum State {
        case text
        /// After ESC.
        case escape
        /// In `ESC [ … letter`, for example a colour.
        case controlSequence
        /// In `ESC ] … BEL` or `ESC ] … ESC \`, for example a window title.
        case string
        case stringEscape
    }

    private let limits: Limits
    private var state = State.text
    private var output = BrewOutput()
    private var keptBytes = 0
    private var line: [UInt8] = []
    /// A carriage return was seen. What follows replaces the line, unless it is the end of it.
    private var isRewriting = false

    init(limits: Limits = Limits()) {
        self.limits = limits
    }

    mutating func append(_ bytes: UnsafeRawBufferPointer) {
        guard !bytes.isEmpty else { return }
        for byte in bytes {
            switch state {
            case .text:
                appendText(byte)
            case .escape:
                switch byte {
                case UInt8(ascii: "["): state = .controlSequence
                case UInt8(ascii: "]"), UInt8(ascii: "P"), UInt8(ascii: "X"), UInt8(ascii: "^"), UInt8(ascii: "_"):
                    state = .string
                case 0x20...0x2F: break
                default: state = .text
                }
            case .controlSequence:
                if (0x40...0x7E).contains(byte) {
                    state = .text
                } else if byte < 0x20 {
                    // Not a real sequence. Don't swallow the end of the line.
                    state = .text
                    appendText(byte)
                }
            case .string:
                switch byte {
                case 0x07: state = .text
                case 0x1B: state = .stringEscape
                case 0x0A:
                    state = .text
                    appendText(byte)
                default: break
                }
            case .stringEscape:
                state = byte == UInt8(ascii: "\\") ? .text : .string
            }
        }
        output.revision += 1
    }

    /// Call at the end, so a last line without a line ending counts too.
    mutating func finish() {
        guard !line.isEmpty else { return }
        keepLine(line.count)
        output.revision += 1
    }

    var snapshot: BrewOutput {
        var snapshot = output
        let readable = line.count - Self.incompleteCharacterLength(in: line)
        if readable > 0 {
            snapshot.unfinishedLine = String(decoding: line[..<readable], as: UTF8.self)
        }
        return snapshot
    }

    private mutating func appendText(_ byte: UInt8) {
        switch byte {
        case 0x0A:
            keepLine(line.count)
            isRewriting = false
        case 0x0D:
            isRewriting = true
        case 0x1B:
            state = .escape
        case 0x09, 0x20...0x7E, 0x80...0xFF:
            if isRewriting {
                line.removeAll(keepingCapacity: true)
                isRewriting = false
            }
            if line.count >= limits.bytesPerLine {
                keepLine(line.count - Self.incompleteCharacterLength(in: line))
            }
            line.append(byte)
        default:
            break  // Bells and other codes that don't print anything.
        }
    }

    /// Moves the first `length` bytes of the current line to the kept lines.
    private mutating func keepLine(_ length: Int) {
        output.lines.append(String(decoding: line[..<length], as: UTF8.self))
        line.removeFirst(length)
        keptBytes += length

        // Dropping from the front moves everything else, so do it once in a while and not per line.
        guard output.lines.count > limits.lines + limits.lines / 4 || keptBytes > limits.bytes + limits.bytes / 4
        else { return }
        var dropped = max(0, output.lines.count - limits.lines)
        var bytes = output.lines[..<dropped].reduce(0) { $0 + $1.utf8.count }
        while keptBytes - bytes > limits.bytes, dropped < output.lines.count - 1 {
            bytes += output.lines[dropped].utf8.count
            dropped += 1
        }
        output.lines.removeFirst(dropped)
        output.omittedLineCount += dropped
        keptBytes -= bytes
    }

    /// How many bytes at the end are the start of a character that isn't complete yet.
    private static func incompleteCharacterLength(in bytes: [UInt8]) -> Int {
        for length in 1...3 where length <= bytes.count {
            let byte = bytes[bytes.count - length]
            if byte & 0b1100_0000 == 0b1000_0000 { continue }  // The middle of a character.
            let needed = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : byte >= 0xC0 ? 2 : 1
            return needed > length ? length : 0
        }
        return 0
    }
}
