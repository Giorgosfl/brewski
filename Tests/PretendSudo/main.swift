// Stands in for `sudo` in tests and when trying the app. `scripts/fake-brew` calls it. It gives nobody
// any rights: the command just runs as whoever started it.
//
// It does what the manual pages say about `sudo` 1.9.17, as far as that matters here:
// - `-A` runs the program in SUDO_ASKPASS with the question as its only argument, and reads one line
//   from it. Every file but the first three is closed. Without `-A` it does the same if there is no terminal.
// - Three tries, with "Sorry, try again." in between. Nothing at all as an answer ends it at once.
// - Who gave the password isn't asked again for 5 minutes, but only by the same parent process: without
//   a terminal, that is what `sudo` goes by.
// - It runs as administrator, so nobody else can stop it. Here, it ignores being told to.
//
// It looks for these next to the link it was started with:
//   sudo-password    the SHA-256 of the right password, in hexadecimal
//   sudo-touch-id    if there: a finger was enough, so nothing is asked
//   sudo-forgets     if there: asks every time
//   sudo-delay       seconds it takes to find out that a password is wrong. The real one takes about 2
//   sudo-question    asks this instead of "Password:"
//   sudo-log         if there: gets a line for everything that happens
import CryptoKit
import Foundation

let folder = URL(filePath: CommandLine.arguments[0]).deletingLastPathComponent()

func file(_ name: String) -> URL { folder.appending(path: name) }
func contents(_ name: String) -> String? {
    (try? String(contentsOf: file(name), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
}
func say(_ text: String) { fputs(text + "\n", stderr) }
func log(_ text: String) {
    guard let log = fopen(file("sudo-log").path, "r+") else { return }
    fseek(log, 0, SEEK_END)
    fputs(text + "\n", log)
    fclose(log)
}

var usesHelper = false
var words = Array(CommandLine.arguments.dropFirst())
var command: [String] = []
var added: [String: String] = [:]
while !words.isEmpty {
    let word = words.removeFirst()
    switch word {
    case "-A": usesHelper = true
    case "-E": break
    case "-u": words.removeFirst()
    case "--":
        command = words
        words = []
    case _ where word.contains("="):
        let parts = word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        added[String(parts[0])] = String(parts[1])
    default:
        say("sudo: this one doesn't know \(word)")
        exit(1)
    }
}
guard !command.isEmpty else { exit(1) }
signal(SIGINT, SIG_IGN)
signal(SIGTERM, SIG_IGN)

/// The parent, and when it was started, because numbers are reused.
let parent: String = {
    var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getppid()]
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.size
    sysctl(&name, 4, &info, &size, nil, 0)
    let start = info.kp_proc.p_un.__p_starttime
    return "\(getppid()) \(start.tv_sec).\(start.tv_usec)"
}()

func isRemembered() -> Bool {
    guard contents("sudo-forgets") == nil, contents("sudo-remembered") == parent,
          let made = (try? FileManager.default.attributesOfItem(atPath: file("sudo-remembered").path))?[.modificationDate] as? Date
    else { return false }
    return -made.timeIntervalSinceNow < 300
}

/// What the helper printed up to the end of the first line. `nil` if that was nothing at all.
func ask(_ helper: String, _ question: String) -> Data? {
    var ends: [Int32] = [0, 0]
    pipe(&ends)
    var actions: posix_spawn_file_actions_t?
    posix_spawn_file_actions_init(&actions)
    posix_spawn_file_actions_adddup2(&actions, 0, 0)
    posix_spawn_file_actions_adddup2(&actions, ends[1], 1)
    posix_spawn_file_actions_adddup2(&actions, 2, 2)
    var attributes: posix_spawnattr_t?
    posix_spawnattr_init(&attributes)
    var defaults = sigset_t()
    sigfillset(&defaults)
    posix_spawnattr_setsigdefault(&attributes, &defaults)
    posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF))
    var pid: pid_t = 0
    var argv = [strdup(helper), strdup(question), nil]
    let error = posix_spawn(&pid, helper, &actions, &attributes, &argv, environ)
    close(ends[1])
    guard error == 0 else {
        say("sudo: unable to run \(helper): \(String(cString: strerror(error)))")
        return nil
    }
    let said = FileHandle(fileDescriptor: ends[0], closeOnDealloc: true).readDataToEndOfFile()
    var status: Int32 = 0
    while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
    return said.isEmpty ? nil : said.prefix { $0 != 0x0A && $0 != 0x0D }
}

func authenticate(usesHelper: Bool) -> Bool {
    if contents("sudo-touch-id") != nil {
        log("finger")
        return true
    }
    if isRemembered() {
        log("remembered")
        return true
    }
    let environment = ProcessInfo.processInfo.environment
    guard let helper = environment["SUDO_ASKPASS"], !helper.isEmpty else {
        if usesHelper {
            say("sudo: no askpass program specified, try setting SUDO_ASKPASS")
        } else {
            say("sudo: a terminal is required to read the password; either use ssh's -t option or configure an askpass helper")
            say("sudo: a password is required")
        }
        log("no way to ask")
        return false
    }
    let right = contents("sudo-password")
    let tries = 3
    for number in 1...tries {
        guard let answer = ask(helper, contents("sudo-question") ?? "Password:") else {
            say("sudo: no password was provided")
            say("sudo: a password is required")
            log("nothing")
            return false
        }
        if SHA256.hash(data: answer).map({ String(format: "%02x", $0) }).joined() == right {
            log("right")
            try? Data(parent.utf8).write(to: file("sudo-remembered"))
            return true
        }
        log("wrong")
        Thread.sleep(forTimeInterval: contents("sudo-delay").flatMap(Double.init) ?? 0)
        if number < tries { say("Sorry, try again.") }
    }
    say("sudo: \(tries) incorrect password attempts")
    return false
}

guard authenticate(usesHelper: usesHelper) else { exit(1) }
var environment = ProcessInfo.processInfo.environment.merging(added) { _, new in new }
// The command gets a new, clean environment, except for a few things.
environment["SUDO_ASKPASS"] = nil
let process = Process()
process.executableURL = URL(filePath: command[0])
process.arguments = Array(command.dropFirst())
process.environment = environment
do {
    try process.run()
} catch {
    say("sudo: \(command[0]): command not found")
    exit(1)
}
process.waitUntilExit()
exit(process.terminationStatus)
