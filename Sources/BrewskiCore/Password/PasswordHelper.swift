import Foundation
import Security

/// The program that `sudo` runs to get the password, and how to recognise it when it calls.
public struct PasswordHelper: Hashable, Sendable {
    let program: URL
    /// The only program it may be started by.
    let sudo: SudoProgram
    /// Of exactly this build of it. macOS makes sure that a running program is what this says.
    let signature: String

    /// - Returns: `nil` if it isn't there, or isn't signed.
    init?(program: URL, sudo: SudoProgram) {
        var code: SecStaticCode?
        var information: CFDictionary?
        guard SecStaticCodeCreateWithPath(program as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, [], nil) == errSecSuccess,
              SecCodeCopySigningInformation(code, [], &information) == errSecSuccess,
              let hash = (information as? [String: Any])?[kSecCodeInfoUnique as String] as? Data
        else { return nil }
        self.program = program
        self.sudo = sudo
        signature = hash.map { String(format: "%02x", $0) }.joined()
    }

    /// The one that came with the app, which is next to the app's own program. Also in a debug build.
    /// - Parameter pretendSudo: Stands in for the real one, to try things out. Never both.
    public static func forApp(pretendSudo: URL? = nil) -> PasswordHelper? {
        guard let folder = Bundle.main.executableURL?.deletingLastPathComponent() else { return nil }
        return PasswordHelper(
            program: folder.appending(path: "BrewskiAsk"), sudo: pretendSudo.map(SudoProgram.init(pretend:)) ?? .real)
    }
}

/// What asks for the password. In the app that is always the real one.
struct SudoProgram: Hashable, Sendable {
    let path: String
    let isAdministrator: Bool

    /// On the part of the disk that nobody can change, not even an administrator.
    static let real = SudoProgram(path: "/usr/bin/sudo", isAdministrator: true)

    private init(path: String, isAdministrator: Bool) {
        self.path = path
        self.isAdministrator = isAdministrator
    }

    /// `PretendSudo`, or a link to it.
    init(pretend: URL) {
        self.init(path: ProcessDetails.realPath(pretend.path) ?? pretend.path, isAdministrator: false)
    }

    func isRunning(as process: ProcessDetails) -> Bool {
        (!isAdministrator || process.owner == 0) && ProcessDetails.program(of: process.pid) == path
    }
}

/// A process that is running now, also if it belongs to someone else.
struct ProcessDetails: Hashable {
    let pid: pid_t
    let parent: pid_t
    /// Whose rights it has.
    let owner: uid_t
    /// Numbers are reused, so the number alone doesn't say it is still the same process.
    let startedAt: Int64

    init(_ process: kinfo_proc) {
        pid = process.kp_proc.p_pid
        parent = process.kp_eproc.e_ppid
        owner = process.kp_eproc.e_ucred.cr_uid
        let start = process.kp_proc.p_un.__p_starttime
        startedAt = Int64(start.tv_sec) * 1_000_000 + Int64(start.tv_usec)
    }

    /// `nil` if there is no such process.
    init?(of pid: pid_t) {
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var process = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.size
        guard sysctl(&name, 4, &process, &size, nil, 0) == 0, size > 0, process.kp_proc.p_pid == pid else { return nil }
        self.init(process)
    }

    /// The file it was started from, without links.
    static func program(of pid: pid_t) -> String? {
        withUnsafeTemporaryAllocation(byteCount: 4 * Int(MAXPATHLEN), alignment: 1) { buffer in
            let length = proc_pidpath(pid, buffer.baseAddress, UInt32(buffer.count))
            return length > 0 ? String(decoding: buffer[..<Int(length)], as: UTF8.self) : nil
        }
    }

    static func realPath(_ path: String) -> String? {
        guard let real = realpath(path, nil) else { return nil }
        defer { free(real) }
        return String(cString: real)
    }
}
