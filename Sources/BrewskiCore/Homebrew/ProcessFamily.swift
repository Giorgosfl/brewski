import Darwin

/// Finds everything a command started, so all of it can be stopped.
///
/// A signal to one process group isn't enough: Homebrew gives many of its helpers a group of
/// their own, and runs some steps in a session of their own. The command itself is started as
/// the leader of a new session, so whatever it starts carries its session number, also after the
/// helper's own parent is gone. Anything that moved to another session is found through its parent.
///
/// What runs as administrator can't be stopped by us, and what it started shouldn't be: half an
/// installer is worse than a whole one. Those are kept apart.
struct ProcessFamily {
    private struct Member: Hashable {
        let pid: pid_t
        /// Numbers are reused, so the number alone doesn't say it is still the same process.
        let startedAt: Int64
    }

    let leader: pid_t
    private var sessions: Set<pid_t>
    private var members: Set<Member> = []
    /// Everything that runs as administrator, and what that started.
    private var administrators: Set<Member> = []
    /// What the job itself started as administrator: `sudo`, or what it turned into.
    private var steps: Set<Member> = []
    /// Counts as one too, although it isn't.
    private let pretendSudo: SudoProgram?

    init(leader: pid_t, pretendSudo: SudoProgram? = nil) {
        self.leader = leader
        self.pretendSudo = pretendSudo
        sessions = [leader]
    }

    /// Everything still running that can be stopped, not counting the leader.
    var others: [pid_t] { members.subtracting(administrators).map(\.pid).filter { $0 != leader } }

    /// Whether a step that runs as administrator isn't finished yet. Not so for something that such a
    /// step left behind on purpose.
    var hasAdministratorStep: Bool { !steps.isEmpty }

    /// Whether anything is left that can't be stopped.
    var hasAdministrators: Bool { !administrators.isEmpty }

    /// The ones a signal to the leader's group can't have reached and Homebrew doesn't pass it on to.
    var inOtherSessions: [pid_t] { others.filter { getsid($0) != leader } }

    /// Looks again at what is running.
    mutating func refresh() {
        var found: Set<Member> = []
        var children: [pid_t: [Member]] = [:]
        var details: [pid_t: ProcessDetails] = [:]
        let own = getpid()

        for process in Self.runningProcesses() where process.pid > 1 && process.pid != own {
            let member = Member(pid: process.pid, startedAt: process.startedAt)
            details[process.pid] = process
            children[process.parent, default: []].append(member)
            if members.contains(member) || sessions.contains(getsid(process.pid)) {
                found.insert(member)
            }
        }
        var toVisit = found.map(\.pid) + [leader]
        while let pid = toVisit.popLast() {
            for child in children[pid] ?? [] where found.insert(child).inserted {
                toVisit.append(child.pid)
            }
        }

        members = found
        // From the top down, so what an administrator started is known as such.
        let top = found.filter { member in details[member.pid].map(isAdministrator) == true }
        var all = top
        toVisit = top.map(\.pid)
        while let pid = toVisit.popLast() {
            for child in children[pid] ?? [] where all.insert(child).inserted {
                toVisit.append(child.pid)
            }
        }
        administrators = all
        let pids = Set(all.map(\.pid))
        steps = steps.intersection(found).union(top.filter { member in
            // Its parent is one of us, and not an administrator or gone.
            details[member.pid].map { $0.parent > 1 && !pids.contains($0.parent) } == true
        })
        // Forgets sessions that ended, because their number can be given to something else.
        sessions = Set(found.map { getsid($0.pid) }.filter { $0 > 1 && $0 != getsid(own) })
        sessions.insert(leader)
    }

    private func isAdministrator(_ process: ProcessDetails) -> Bool {
        process.pid != leader && (process.owner == 0 || pretendSudo?.isRunning(as: process) == true)
    }

    private static func runningProcesses() -> [ProcessDetails] {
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
                return ProcessDetails(process)
            }
        }
        return []
    }
}
