import Foundation
import Testing

@testable import BrewskiCore

@Suite struct NoticeWordingTests {
    private func wording(
        deprecated: CatalogItem.Notice? = nil, disabled: CatalogItem.Notice? = nil, isGone: Bool = false,
        now: String = "2026-12-28T12:00:00Z", timeZone: String = "GMT"
    ) throws -> NoticeWording? {
        NoticeWording(
            CatalogItem(
                kind: .commandLineTool, token: "sample", displayName: "sample", deprecation: deprecated, disabling: disabled),
            isGone: isGone, today: try Date(now, strategy: .iso8601), timeZone: try #require(TimeZone(identifier: timeZone)),
            locale: Locale(identifier: "en_GB"))
    }

    private func dates(_ notice: CatalogItem.Notice, now: String = "2026-12-28T12:00:00Z", timeZone: String = "GMT") throws -> [String] {
        try #require(try wording(deprecated: notice, now: now, timeZone: timeZone)).dates
    }

    @Test func nothingToWarnAbout() throws {
        #expect(try wording() == nil)
    }

    // MARK: Dates

    @Test func aDateHomebrewHasSetIsNoEstimate() throws {
        #expect(try dates(.init(date: "2026-07-17", plannedEnd: "2027-01-05"))
            == ["Phasing out since 17 July 2026.", "Homebrew plans to make it unavailable on 5 January 2027."])
        // Not later than 12 months, but years.
        #expect(try dates(.init(date: "2022-03-13", plannedEnd: "2030-12-31")).last
            == "Homebrew plans to make it unavailable on 31 December 2030.")
        // Some only have an end.
        #expect(try dates(.init(plannedEnd: "2027-01-06")) == ["Homebrew plans to make it unavailable on 6 January 2027."])
    }

    @Test func withoutADateItIsAnEstimateAndSaysSo() throws {
        let text = try dates(.init(date: "2026-07-28"))
        #expect(text.count == 2)
        #expect(text[1] == "Expected to become unavailable around 28 July 2027. "
            + "That is an estimate: Homebrew usually waits a year, and hasn't set a date.")
    }

    /// Homebrew itself says it up to and including the day.
    @Test func anEstimateThatHasPassedIsLeftOut() throws {
        #expect(try dates(.init(date: "2025-12-28")).count == 2)
        #expect(try dates(.init(date: "2025-12-27")) == ["Phasing out since 27 December 2025."])
    }

    @Test func aYearFromALeapDay() throws {
        #expect(try dates(.init(date: "2028-02-29"), now: "2028-03-01T12:00:00Z")[1]
            .hasPrefix("Expected to become unavailable around 28 February 2029."))
    }

    /// Homebrew here hasn't got the newest list yet.
    @Test func aPlannedEndThatHasPassed() throws {
        #expect(try dates(.init(plannedEnd: "2026-12-28")) == ["Homebrew planned to make it unavailable on 28 December 2026."])
    }

    @Test func somethingUnavailableHasNoEndToCome() throws {
        let both = try #require(try wording(
            deprecated: .init(date: "2026-09-14"), disabled: .init(date: "2026-12-14")))
        #expect(both.stage == .unavailable)
        #expect(both.dates == ["Unavailable since 14 December 2026."])
    }

    /// The day where the person is counts. In Athens it is the 28th two hours earlier than in London.
    @Test func theDayIsTheOneHere() throws {
        #expect(try dates(.init(date: "2026-12-28"), now: "2026-12-27T22:30:00Z", timeZone: "Europe/Athens")[0]
            == "Phasing out since 28 December 2026.")
        #expect(try dates(.init(date: "2026-12-28"), now: "2026-12-27T22:30:00Z")[0]
            == "Date given by Homebrew: 28 December 2026.")
        #expect(try dates(.init(date: "2026-12-28"), now: "2026-12-29T03:00:00Z", timeZone: "America/New_York")[0]
            == "Phasing out since 28 December 2026.")
    }

    @Test func datesThatMakeNoSense() throws {
        #expect(try dates(.init(date: "soon")) == ["Date given by Homebrew: soon."])
        #expect(try dates(.init(date: " ", plannedEnd: "later")) == ["Homebrew's planned end date: later."])
        #expect(try dates(.init()) == [])
    }

    // MARK: Reasons

    /// All of those in Homebrew's `deprecate_disable.rb`.
    @Test(arguments: [
        "does_not_build", "no_license", "repo_archived", "repo_removed", "unmaintained", "unreachable", "unsupported",
        "deprecated_upstream", "versioned_formula", "checksum_mismatch", "discontinued", "moved_to_mas",
        "no_longer_available", "no_longer_meets_criteria", "fails_gatekeeper_check",
    ])
    func everyCodeHasWords(code: String) throws {
        let wording = try #require(try wording(deprecated: .init(reason: code)))
        #expect(wording.reason?.contains("_") == false)
        #expect(wording.reason?.contains("Homebrew's reason") == false)
        #expect(!wording.shortReason.contains("“"))
        #expect(wording.shortReason.count <= 45)
    }

    @Test func freeTextIsQuoted() throws {
        let free = try #require(try wording(deprecated: .init(reason: "needs EOL `gtk+` and `tcl-tk@8`")))
        #expect(free.reason == "Homebrew's reason: “needs EOL gtk+ and tcl-tk@8”.")
        #expect(free.shortReason == "“needs EOL gtk+ and tcl-tk@8”")
        #expect(try wording(deprecated: .init(reason: "some_new_code"))?.shortReason == "“some new code”")
    }

    @Test func noReason() throws {
        let wording = try #require(try wording(disabled: .init(reason: "  ")))
        #expect(wording.reason == nil)
        #expect(wording.shortReason == "Homebrew gives no reason")
    }

    @Test func whatOnlyTheWeakerNoticeSaysIsKept() throws {
        let other = CatalogItem.ID(kind: .app, token: "other")
        let both = try #require(try wording(
            deprecated: .init(reason: "discontinued", replacement: other), disabled: .init(date: "2026-12-01")))
        #expect(both.title == "This can no longer be installed")
        #expect(both.reason == "Its makers have stopped developing it.")
        #expect(both.replacement == other)
        #expect(both.replacementText == "Homebrew suggests using other instead (an app).")
    }

    @Test func itselfIsNoReplacement() throws {
        let itself = CatalogItem.ID(kind: .commandLineTool, token: "sample")
        #expect(try wording(deprecated: .init(replacement: itself))?.replacement == nil)
    }

    // MARK: Gone

    @Test func goneFromTheOfficialList() throws {
        let gone = try #require(try wording(isGone: true))
        #expect(gone.stage == .unavailable)
        #expect(gone.title == "This can no longer be installed")
        #expect(gone.reason == "It came from Homebrew's official list, but isn't in there any more.")
        #expect(gone.shortReason == "No longer in Homebrew's official list")
        #expect(gone.dates == [])
    }

    /// What was announced before it went no longer matters, but why does.
    @Test func goneAfterItWasPhasedOut() throws {
        let gone = try #require(try wording(
            deprecated: .init(reason: "unsupported", date: "2026-10-01", plannedEnd: "2027-10-01"), isGone: true))
        #expect(gone.stage == .unavailable)
        #expect(gone.reason
            == "Its makers no longer support it. It came from Homebrew's official list, but isn't in there any more.")
        #expect(gone.dates == [])
    }
}
