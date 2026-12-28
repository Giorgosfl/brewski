import Darwin
import Synchronization

/// A password, for as short as possible.
///
/// It has one copy of its own, which is kept out of the swap file and wiped after use. It can't be
/// printed by accident, and never becomes a `String` again.
///
/// What this can't do: the text it is made from was a `String`, and before that it was in a text field.
/// Swift and AppKit make copies of those, and leave them in memory until something else is put there.
/// So make this right away, empty the field, and keep the text nowhere.
public final class Secret: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// `sudo` reads no more than this.
    public static let maximumLength = 1_023

    /// Only touched while `isErased` is locked.
    private nonisolated(unsafe) let bytes: UnsafeMutableRawBufferPointer
    private let isErased = Mutex(false)

    /// `nil` if it can't be a password: nothing, too long, or with a line ending in it.
    public init?(_ text: String) {
        var text = text
        let bytes = text.withUTF8 { source -> UnsafeMutableRawBufferPointer? in
            guard !source.isEmpty, source.count <= Self.maximumLength,
                  !source.contains(where: { $0 == 0 || $0 == 0x0A || $0 == 0x0D })
            else { return nil }
            let bytes = UnsafeMutableRawBufferPointer.allocate(byteCount: source.count, alignment: 1)
            mlock(bytes.baseAddress, bytes.count)
            bytes.copyBytes(from: source)
            return bytes
        }
        guard let bytes else { return nil }
        self.bytes = bytes
    }

    deinit {
        erase()
        munlock(bytes.baseAddress, bytes.count)
        bytes.deallocate()
    }

    /// Hands out the bytes one time, and wipes them. After that there is nothing to hand out.
    func use<Result>(_ body: (UnsafeRawBufferPointer) -> Result) -> Result? {
        isErased.withLock { isErased in
            guard !isErased else { return nil }
            defer {
                wipe()
                isErased = true
            }
            return body(UnsafeRawBufferPointer(bytes))
        }
    }

    var isWiped: Bool { isErased.withLock(\.self) }

    func erase() {
        isErased.withLock { isErased in
            wipe()
            isErased = true
        }
    }

    private func wipe() {
        // Not `memset`, which may be left out because nobody reads the result.
        memset_s(bytes.baseAddress, bytes.count, 0, bytes.count)
    }

    public var description: String { "a password" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}
