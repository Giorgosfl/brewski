import Darwin

/// Finds everything a command started, so all of it can be stopped.
///
/// A signal to one process group isn't enough: Homebrew gives many of its helpers a group of
/// their own, and runs some steps in a session of their own. The command itself is started as
/// the leader of a new session, so whatever it starts carries its session number, also after the
/// helper's own parent is gone. Anything that moved to another session is found through its parent.
struct ProcessFamily {
    private struct Member: Hashable {
        let pid: pid_t
        /// Numbers are reused, so the number alone doesn't say it is still the same process.
        let startedAt: Int64
    }

    let leader: pid_t
    private var sessions: Set<pid_t>
    private var members: Set<Member> = []

    init(leader: pid_t) {
        self.leader = leader
        sessions = [leader]
    }

    /// Everything still running, not counting the leader.
    var others: [pid_t] { members.map(\.pid).filter { $0 != leader } }

    /// The ones a signal to the leader's group can't have reached and Homebrew doesn't pass it on to.
    var inOtherSessions: [pid_t] { others.filter { getsid($0) != leader } }

    /// Looks again at what is running.
    mutating func refresh() {
        var found: Set<Member> = []
        var children: [pid_t: [Member]] = [:]
        let own = getpid()

        for process in Self.runningProcesses() where process.pid > 1 && process.pid != own {
            children[process.parent, default: []].append(process.member)
            if members.contains(process.member) || sessions.contains(getsid(process.pid)) {
                found.insert(process.member)
            }
        }
        var toVisit = found.map(\.pid) + [leader]
        while let pid = toVisit.popLast() {
            for child in children[pid] ?? [] where found.insert(child).inserted {
                toVisit.append(child.pid)
            }
        }

        members = found
        // Forgets sessions that ended, because their number can be given to something else.
        sessions = Set(found.map { getsid($0.pid) }.filter { $0 > 1 && $0 != getsid(own) })
        sessions.insert(leader)
    }

    private struct Running {
        let member: Member
        let parent: pid_t
        var pid: pid_t { member.pid }
    }

    private static func runningProcesses() -> [Running] {
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        let stride = MemoryLayout<kinfo_proc>.stride
        // The number of processes can grow between asking for the size and for the list.
        for _ in 0..<5 {
            var size = 0
            guard sysctl(&name, 3, nil, &size, nil, 0) == 0 else { return [] }
            size += 64 * stride
            var processes = [kinfo_proc](repeating: kinfo_proc(), count: size / stride)
            size = processes.count * stride
            guard sysctl(&name, 3, &processes, &size, nil, 0) == 0 else { continue }
            return processes[..<(size / stride)].compactMap { process in
                // A zombie has already ended and is only waiting for its parent to notice.
                guard Int32(process.kp_proc.p_stat) != SZOMB else { return nil }
                let start = process.kp_proc.p_un.__p_starttime
                return Running(
                    member: Member(
                        pid: process.kp_proc.p_pid,
                        startedAt: Int64(start.tv_sec) * 1_000_000 + Int64(start.tv_usec)
                    ),
                    parent: process.kp_eproc.e_ppid
                )
            }
        }
        return []
    }
}
