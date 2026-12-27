import Darwin
import Foundation

/// A program that was started, and the pipes to read what it prints.
///
/// Foundation's `Process` can't start a program in a session of its own. That is what makes sure
/// nothing can wait for typed input: such a program has no terminal, so opening `/dev/tty`, as
/// `sudo` does, fails at once.
struct ChildProcess {
    struct StartError: Error {
        let message: String
    }

    let pid: pid_t
    /// Standard output, together with standard error unless that one is separate. Doesn't block.
    let output: Int32
    let separateErrors: Int32?

    init(executable: URL, arguments: [String], environment: [String: String], separatesErrors: Bool) throws(StartError) {
        let output = try Self.makePipe()
        var errors: (read: Int32, write: Int32)?
        if separatesErrors {
            do {
                errors = try Self.makePipe()
            } catch {
                close(output.read)
                close(output.write)
                throw error
            }
        }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        // Reading input ends immediately instead of waiting.
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, output.write, STDOUT_FILENO)
        // One pipe for both keeps the lines in the order they were printed.
        posix_spawn_file_actions_adddup2(&actions, errors?.write ?? output.write, STDERR_FILENO)
        // Where a Mac app normally runs. `brew` refuses to start in a folder that is gone.
        posix_spawn_file_actions_addchdir_np(&actions, "/")

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        // Close every other file, and undo any signal settings of the app.
        posix_spawnattr_setflags(
            &attributes,
            Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK)
        )
        var signals = sigset_t()
        sigfillset(&signals)
        posix_spawnattr_setsigdefault(&attributes, &signals)
        sigemptyset(&signals)
        posix_spawnattr_setsigmask(&attributes, &signals)

        var argv = ([executable.path] + arguments).map { strdup($0) } + [nil]
        var envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }

        var pid: pid_t = 0
        let error = posix_spawn(&pid, executable.path, &actions, &attributes, &argv, &envp)

        close(output.write)
        if let errors { close(errors.write) }
        guard error == 0 else {
            close(output.read)
            if let errors { close(errors.read) }
            throw StartError(message: String(cString: strerror(error)))
        }
        self.pid = pid
        self.output = output.read
        separateErrors = errors?.read
    }

    /// Whether it has ended. Doesn't clean it up, so its number stays reserved until `reap()`.
    var hasExited: Bool {
        var info = siginfo_t()
        return waitid(P_PID, id_t(pid), &info, WEXITED | WNOHANG | WNOWAIT) == 0 && info.si_pid == pid
    }

    /// Its exit code, or 128 plus the signal that ended it. Waits if it is still running.
    func reap() -> Int32 {
        var status: Int32 = 0
        while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
        let signal = status & 0x7F
        return signal == 0 ? (status >> 8) & 0xFF : 128 + signal
    }

    private static func makePipe() throws(StartError) -> (read: Int32, write: Int32) {
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { throw StartError(message: String(cString: strerror(errno))) }
        // Keep them out of anything else the app starts.
        ends.forEach { _ = fcntl($0, F_SETFD, FD_CLOEXEC) }
        _ = fcntl(ends[0], F_SETFL, O_NONBLOCK)
        return (ends[0], ends[1])
    }
}
