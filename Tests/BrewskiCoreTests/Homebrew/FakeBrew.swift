import Foundation

@testable import BrewskiCore

/// `scripts/fake-brew`, which never changes anything. The first argument says how it behaves.
enum FakeBrew {
    static let executable = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "scripts/fake-brew")

    /// Waits much less than the app does before using force, to keep the tests short.
    static func runner(politeWait: Duration = .seconds(20), firmWait: Duration = .milliseconds(300)) -> BrewRunner {
        BrewRunner(executable: executable, politeWait: politeWait, firmWait: firmWait)
    }

    static func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "brewski-test-\(UUID().uuidString)")
    }

    /// The process numbers a fake command wrote to a file.
    static func processes(in file: URL) throws -> [pid_t] {
        try String(contentsOf: file, encoding: .utf8).split(separator: "\n").compactMap { pid_t($0) }
    }

    static func isRunning(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 }
}

struct TookTooLong: Error {}

/// How long the processor worked on something. Unlike the time on the clock, that is about the same
/// when the Mac is busy with other things.
func workingTime(_ work: () throws -> Void) rethrows -> Duration {
    let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
    try work()
    return .nanoseconds(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
}

/// Checks again and again until something is true.
func eventually(
    within limit: Duration = .seconds(20),
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () throws -> Bool
) async throws {
    let start = ContinuousClock.now
    while try !condition() {
        guard start.duration(to: .now) < limit else { throw TookTooLong() }
        try await Task.sleep(for: .milliseconds(10))
    }
}

extension BrewRun {
    /// The fake commands that wait to be stopped say "ready" first.
    func untilReady() async throws {
        try await eventually { output.text.contains("ready") }
    }
}
