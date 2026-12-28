import Darwin
import Foundation
import Security

/// Where a running job can ask for the password. There is one per job, and it is gone when the job is.
///
/// It is a socket in a folder that only this user can open. `sudo` runs `BrewskiAsk`, which connects to
/// it. "Asking for the admin password" in CONTRIBUTING.md says what this has to protect against.
/// Whoever doesn't pass every check is disconnected, and nobody gets to see anything of it.
///
/// Everything happens on the queue it was made with, which is what makes this safe to share.
final class PasswordDesk: @unchecked Sendable {
    struct NotPossible: Error {}

    /// Someone who connected.
    private final class Visitor: @unchecked Sendable {
        let connection: Int32
        let token: audit_token_t
        var said: [UInt8] = []
        var reader: (any DispatchSourceRead)?

        init(connection: Int32, token: audit_token_t) {
            self.connection = connection
            self.token = token
        }

        /// The end of the connection said this about itself to macOS, not to us.
        var pid: pid_t { pid_t(bitPattern: token.val.5) }
        var user: uid_t { token.val.1 }
    }

    private struct Question {
        let request: PasswordRequest
        let visitor: Visitor
        let sudo: ProcessDetails
    }

    private static let keyLength = 32
    private static let longestQuestion = 1_000
    /// How long someone gets to say who they are. Our own helper does so at once.
    private static let patience = DispatchTimeInterval.seconds(5)
    private static let maximumVisitors = 8
    /// How many tries `sudo` gives, unless someone changed that.
    private static let usualTries = 3

    /// What goes in SUDO_ASKPASS.
    let program: String

    private let helper: PasswordHelper
    private let queue: DispatchQueue
    private let folder: String
    private let key: [UInt8]
    /// Called with the question that is open, or `nil` once it isn't any more.
    private var onChange: ((PasswordRequest?) -> Void)?
    private var listener: (any DispatchSourceRead)?
    private var leader: pid_t?
    private var visitors: [Int32: Visitor] = [:]
    private var question: Question?
    /// How often each `sudo` got an answer, and to which questions.
    private var answered: [ProcessDetails: [String]] = [:]

    /// - Parameter place: Where to make the folder. Normally the user's own temporary folder, which
    ///   other accounts can't look into either.
    init(
        helper: PasswordHelper, queue: DispatchQueue, in place: String? = nil,
        onChange: @escaping (PasswordRequest?) -> Void
    ) throws(NotPossible) {
        self.helper = helper
        self.queue = queue
        self.onChange = onChange

        var template = Array(((place ?? Self.temporaryFolder) + "/brewski-ask.XXXXXXXXXX").utf8CString)
        // Makes a new one that only this user can open.
        guard let made = mkdtemp(&template) else { throw NotPossible() }
        folder = String(cString: made)
        program = folder + "/ask"

        var key = [UInt8](repeating: 0, count: Self.keyLength)
        guard SecRandomCopyBytes(kSecRandomDefault, key.count, &key) == errSecSuccess else {
            rmdir(folder)
            throw NotPossible()
        }
        self.key = key
        guard writeKey(), symlink(helper.program.path, program) == 0, let socket = listen() else {
            removeFolder()
            throw NotPossible()
        }

        let listener = DispatchSource.makeReadSource(fileDescriptor: socket, queue: queue)
        listener.setEventHandler { [weak self] in self?.welcome(socket) }
        listener.setCancelHandler { Darwin.close(socket) }
        self.listener = listener
        listener.activate()
    }

    /// Until this is called, everyone is turned away.
    /// - Parameter leader: The job itself. It has to stay our child until `close()`, so that its number
    ///   can't be given to something else.
    func serve(_ leader: pid_t) {
        self.leader = leader
    }

    var hasOpenQuestion: Bool { question != nil }

    /// Hands over the password, if the question is still open and still comes from where it should.
    func answer(_ id: PasswordRequest.ID, with secret: Secret) {
        guard let question, question.request.id == id else { return secret.erase() }
        self.question = nil
        if caller(question.visitor) == question.sudo {
            secret.use { bytes in
                let length = [UInt8(bytes.count >> 8), UInt8(bytes.count & 0xFF)]
                // It is little, so it always fits.
                _ = length.withUnsafeBytes { write(question.visitor.connection, $0.baseAddress, $0.count) }
                _ = write(question.visitor.connection, bytes.baseAddress, bytes.count)
            }
        }
        secret.erase()
        dismiss(question.visitor)
        onChange?(nil)
    }

    /// Says no to whoever is asking, and to everyone after that. `sudo` then gives up.
    func close() {
        listener?.cancel()
        listener = nil
        leader = nil
        visitors.values.forEach(dismiss)
        if question != nil {
            question = nil
            onChange?(nil)
        }
        onChange = nil
        removeFolder()
    }

    // MARK: Visitors

    private func welcome(_ socket: Int32) {
        let connection = accept(socket, nil, nil)
        guard connection >= 0 else { return }
        _ = fcntl(connection, F_SETFD, FD_CLOEXEC)
        _ = fcntl(connection, F_SETFL, O_NONBLOCK)
        var on: Int32 = 1
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))

        var token = audit_token_t()
        var size = socklen_t(MemoryLayout<audit_token_t>.size)
        guard visitors.count < Self.maximumVisitors,
              getsockopt(connection, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0
        else {
            Darwin.close(connection)
            return
        }
        let visitor = Visitor(connection: connection, token: token)
        visitors[connection] = visitor
        guard caller(visitor) != nil else { return dismiss(visitor) }

        let reader = DispatchSource.makeReadSource(fileDescriptor: connection, queue: queue)
        reader.setEventHandler { [weak self, weak visitor] in
            if let visitor { self?.listen(to: visitor) }
        }
        reader.setCancelHandler { Darwin.close(connection) }
        visitor.reader = reader
        reader.activate()
        queue.asyncAfter(deadline: .now() + Self.patience) { [weak self, weak visitor] in
            guard let self, let visitor, question?.visitor !== visitor else { return }
            dismiss(visitor)
        }
    }

    private func dismiss(_ visitor: Visitor) {
        guard visitors[visitor.connection] === visitor else { return }
        visitors[visitor.connection] = nil
        if let reader = visitor.reader {
            reader.cancel()
        } else {
            Darwin.close(visitor.connection)
        }
    }

    private func listen(to visitor: Visitor) {
        guard visitors[visitor.connection] === visitor else { return }
        var piece = [UInt8](repeating: 0, count: 2_048)
        let count = read(visitor.connection, &piece, piece.count)
        if count == -1, errno == EAGAIN || errno == EINTR { return }
        guard count > 0, question?.visitor !== visitor else {
            // It left, or says more than it should. If it was waiting for the password, that is over.
            let wasWaiting = question?.visitor === visitor
            if wasWaiting { question = nil }
            dismiss(visitor)
            if wasWaiting { onChange?(nil) }
            return
        }
        visitor.said += piece[..<count]

        let start = Self.keyLength + 2
        guard visitor.said.count >= start else { return }
        let length = Int(visitor.said[start - 2]) << 8 | Int(visitor.said[start - 1])
        guard isKey(visitor.said[..<Self.keyLength]), length <= Self.longestQuestion, visitor.said.count <= start + length
        else { return dismiss(visitor) }
        guard visitor.said.count == start + length else { return }
        consider(String(decoding: visitor.said[start...], as: UTF8.self), from: visitor)
    }

    private func consider(_ text: String, from visitor: Visitor) {
        guard question == nil, let sudo = caller(visitor) else { return dismiss(visitor) }
        // Too many wrong ones, and then Homebrew tries again to clean up. Three more tries wouldn't
        // help, and could lock the account.
        guard !answered.contains(where: { $0.key != sudo && $0.value.count >= Self.usualTries }) else { return dismiss(visitor) }

        // The same `sudo` only asks the same thing again if the answer was wrong.
        let request = PasswordRequest(
            isRetry: answered[sudo]?.contains(text) == true, isAnotherStep: answered.keys.contains { $0 != sudo }, question: text)
        answered[sudo, default: []].append(text)
        question = Question(request: request, visitor: visitor, sudo: sudo)
        onChange?(request)
    }

    // MARK: Checks

    /// The `sudo` that this visitor works for, or `nil` if there is anything wrong with it.
    private func caller(_ visitor: Visitor) -> ProcessDetails? {
        guard let leader, visitor.user == geteuid(), isHelper(visitor),
              let process = ProcessDetails(of: visitor.pid),
              let sudo = ProcessDetails(of: process.parent), helper.sudo.isRunning(as: sudo),
              descends(sudo, from: leader),
              // Once more, now that the rest was looked up by number: is it still the same one?
              isHelper(visitor)
        else { return nil }
        return sudo
    }

    /// Asks macOS whether what is running there is our own helper, unchanged.
    private func isHelper(_ visitor: Visitor) -> Bool {
        let token = withUnsafeBytes(of: visitor.token) { Data($0) }
        var code: SecCode?
        var requirement: SecRequirement?
        return SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: token] as CFDictionary, [], &code) == errSecSuccess
            && SecRequirementCreateWithString("cdhash H\"\(helper.signature)\"" as CFString, [], &requirement) == errSecSuccess
            && code != nil && requirement != nil
            && SecCodeCheckValidity(code!, [], requirement) == errSecSuccess
    }

    /// Goes up from parent to parent. Something that lost its parent doesn't count.
    private func descends(_ process: ProcessDetails, from leader: pid_t) -> Bool {
        var process = process
        for _ in 0..<100 {
            if process.parent == leader { return true }
            guard process.parent > 1, let parent = ProcessDetails(of: process.parent), parent.startedAt <= process.startedAt
            else { return false }
            process = parent
        }
        return false
    }

    /// Takes as long for a key that is nearly right as for any other.
    private func isKey(_ other: ArraySlice<UInt8>) -> Bool {
        other.count == key.count && zip(key, other).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    // MARK: The folder

    private static var temporaryFolder: String {
        let path = withUnsafeTemporaryAllocation(of: CChar.self, capacity: Int(PATH_MAX)) { buffer in
            let length = confstr(_CS_DARWIN_USER_TEMP_DIR, buffer.baseAddress, buffer.count)
            return length > 0 && length <= buffer.count ? String(cString: buffer.baseAddress!) : NSTemporaryDirectory()
        }
        return path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    private func writeKey() -> Bool {
        let file = open(folder + "/key", O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard file >= 0 else { return false }
        defer { Darwin.close(file) }
        return write(file, key, key.count) == key.count
    }

    private func listen() -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array((folder + "/socket").utf8)
        guard path.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }

        let listener = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listener >= 0 else { return nil }
        _ = fcntl(listener, F_SETFD, FD_CLOEXEC)
        _ = fcntl(listener, F_SETFL, O_NONBLOCK)
        let isBound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
            }
        }
        guard isBound, chmod(folder + "/socket", 0o600) == 0, Darwin.listen(listener, 8) == 0 else {
            Darwin.close(listener)
            return nil
        }
        return listener
    }

    private func removeFolder() {
        for name in ["ask", "key", "socket"] { unlink(folder + "/" + name) }
        rmdir(folder)
    }
}
