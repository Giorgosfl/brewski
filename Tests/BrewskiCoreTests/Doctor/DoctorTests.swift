import Foundation
import Testing

@testable import BrewskiCore

/// Running the check. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct DoctorTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let fake: FakeHomebrew
    private let homebrew: HomebrewModel
    private let doctor: Doctor
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        let fake = try FakeHomebrew(["doctors": ""])
        self.fake = fake
        homebrew = HomebrewModel(
            locator: BrewLocator(locations: [fake.runner.executable]), queue: queue, defaults: UpdateFixtures.defaults(),
            secondThought: .milliseconds(1))
        doctor = Doctor(queue: queue, homebrew: homebrew, now: { [date] in date })
    }

    private func check(_ words: String = "") async throws -> DoctorReport {
        try fake.write(words, to: "doctor-case")
        doctor.check()
        #expect(doctor.activity != nil)
        #expect(!doctor.canCheck)
        try await eventually { doctor.activity == nil }
        return try #require(doctor.result?.report)
    }

    @Test func nothingWithoutHomebrew() async throws {
        try fake.remove("brew")
        await homebrew.refresh()
        #expect(!doctor.canCheck)
        doctor.check()
        #expect(doctor.activity == nil)
        #expect(queue.jobs.isEmpty)
    }

    @Test func everyKindOfAnswer() async throws {
        await homebrew.refresh()
        // Never by itself.
        #expect(try fake.notes("doctors").isEmpty)
        #expect(doctor.result == nil)
        #expect(try await check().verdict == .ready)
        #expect(doctor.result?.date == date)
        #expect(try await check("harmless").headline == "Only something harmless")
        let several = try await check("harmless problem new tier")
        #expect(several.findings.map(\.weight) == [.problem, .unknown, .harmless])
        #expect(several.words.text.contains("Tier 3"))
        #expect(try await check("garbled").verdict == .unclear)
        let cutOff = try await check("cut-off")
        #expect(cutOff.isIncomplete)
        #expect(cutOff.findings.count == 1)
        guard case .failed = try await check("breaks").verdict else { return #expect(Bool(false)) }
        #expect(try fake.notes("doctors").count == 6)
        // It leaves nothing behind in the activity area.
        #expect(queue.jobs.isEmpty)
    }

    /// That is when it helps most.
    @Test(arguments: ["breaks", "tools-missing"])
    func worksWhenHomebrewDoesNot(how: String) async throws {
        try fake.write(how, to: "version-case")
        await homebrew.refresh()
        #expect(homebrew.runner == nil)
        #expect(try await check("problem").headline == "1 thing needs attention")
    }

    @Test func doesNotRunWhatMayNotBeHomebrew() async throws {
        try fake.write("garbled", to: "version-case")
        await homebrew.refresh()
        #expect(!doctor.canCheck)
    }

    @Test func stoppingKeepsTheLastResult() async throws {
        await homebrew.refresh()
        _ = try await check("harmless")
        try fake.write("slow", to: "doctor-case")
        doctor.check()
        try await eventually { try fake.notes("doctors").count == 2 }
        doctor.stop()
        try await eventually { doctor.activity == nil }
        #expect(doctor.result?.report.headline == "Only something harmless")
        #expect(doctor.canCheck)
    }

    /// Halfway through an install Homebrew would find problems that aren't there.
    @Test func waitsForWhatIsGoingOn() async throws {
        await homebrew.refresh()
        let job = queue.add("Try", BrewCommand(["tidy", fake.folder.appending(path: "bin/tidied").path]), using: fake.runner)
        try await eventually { job.output.text.contains("ready") }
        doctor.check()
        #expect(doctor.activity == .waiting)
        #expect(try fake.notes("doctors").isEmpty)
        queue.cancel(job)
        try await eventually { doctor.result != nil }
        #expect(doctor.result?.report.verdict == .ready)
    }

    @Test func theResultBelongsToOneHomebrew() async throws {
        await homebrew.refresh()
        _ = try await check()
        let other = try FakeHomebrew([:])
        #expect(await homebrew.choose(other.folder))
        #expect(doctor.result == nil)
        await homebrew.findAutomatically()
        #expect(doctor.result != nil)
    }
}
