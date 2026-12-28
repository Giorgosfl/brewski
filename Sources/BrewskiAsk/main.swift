// Passes the admin password from Brewski to `sudo`.
//
// Homebrew runs `sudo -A` when something has to be done as administrator, and `sudo` then runs this
// program and reads the password from what it prints. It asks nobody anything itself: it connects to
// Brewski, which shows the box. "Asking for the admin password" in CONTRIBUTING.md has the whole story.
//
// It uses nothing but the system's own C functions, so there is little that can go wrong with a
// password in it. Whether this program may have the password is up to Brewski, not decided here.
// See `PasswordDesk`, which also has the other half of what is said over the connection.
import Darwin

/// Ends without a password. For `sudo` that is the same as Cancel.
///
/// Says nothing when `sudo` started it, because what it says would end up in Homebrew's output.
func leave() -> Never { exit(1) }

// No copy of its memory on disk if it crashes.
var noCoreFile = rlimit(rlim_cur: 0, rlim_max: 0)
setrlimit(RLIMIT_CORE, &noCoreFile)
// Brewski may be gone by the time something is written.
signal(SIGPIPE, SIG_IGN)
// Never read standard input: it can hold what Homebrew has for the command that comes after this.

// Brewski makes a folder for every job, with a link to this program in it. That link is what `sudo`
// started, so the rest is next to it.
guard let program = CommandLine.arguments.first, let slash = program.lastIndex(of: "/") else { leave() }
let folder = String(program[..<slash])
/// What `sudo` wants to know, usually just "Password:".
let question = CommandLine.arguments.count > 1 ? Array(CommandLine.arguments[1].utf8.prefix(1_000)) : []

func readAll(_ file: Int32, _ buffer: UnsafeMutableRawBufferPointer) -> Bool {
    var done = 0
    while done < buffer.count {
        let count = read(file, buffer.baseAddress! + done, buffer.count - done)
        if count == -1 && errno == EINTR { continue }
        guard count > 0 else { return false }
        done += count
    }
    return true
}

func writeAll(_ file: Int32, _ buffer: UnsafeRawBufferPointer) -> Bool {
    var done = 0
    while done < buffer.count {
        let count = write(file, buffer.baseAddress! + done, buffer.count - done)
        if count == -1 && errno == EINTR { continue }
        guard count > 0 else { return false }
        done += count
    }
    return true
}

// The key of this job: 32 bytes.
let keyFile = open("\(folder)/key", O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
var key = [UInt8](repeating: 0, count: 32)
guard keyFile >= 0, key.withUnsafeMutableBytes({ readAll(keyFile, $0) }) else {
    if isatty(STDERR_FILENO) == 1 { fputs("This is a part of Brewski, and only works from there.\n", stderr) }
    leave()
}
close(keyFile)

var address = sockaddr_un()
address.sun_family = sa_family_t(AF_UNIX)
let path = Array("\(folder)/socket".utf8)
guard path.count < MemoryLayout.size(ofValue: address.sun_path) else { leave() }
withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
let connection = socket(AF_UNIX, SOCK_STREAM, 0)
let isConnected = withUnsafePointer(to: &address) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        connect(connection, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
    }
}
guard isConnected else { leave() }

// Who is asking, and what: the key, the length of the question in two bytes, and the question.
let introduction = key + [UInt8(question.count >> 8), UInt8(question.count & 0xFF)] + question
guard introduction.withUnsafeBytes({ writeAll(connection, $0) }) else { leave() }

// The answer comes the same way: its length, and the password. Until then this waits, for as long as
// the box is open. If Brewski ends or says no, the connection closes.
let answer = UnsafeMutableRawBufferPointer.allocate(byteCount: 1_026, alignment: 1)
mlock(answer.baseAddress, answer.count)
guard readAll(connection, UnsafeMutableRawBufferPointer(rebasing: answer[..<2])) else { leave() }
let length = Int(answer[0]) << 8 | Int(answer[1])
// `sudo` reads one line. All or nothing: half a password would count as a wrong one.
guard length > 0, length <= 1_023,
      readAll(connection, UnsafeMutableRawBufferPointer(rebasing: answer[2..<(2 + length)]))
else {
    memset_s(answer.baseAddress, answer.count, 0, answer.count)
    leave()
}
answer[2 + length] = UInt8(ascii: "\n")
let isPassedOn = writeAll(STDOUT_FILENO, UnsafeRawBufferPointer(rebasing: answer[2...(2 + length)]))
memset_s(answer.baseAddress, answer.count, 0, answer.count)
exit(isPassedOn ? 0 : 1)
