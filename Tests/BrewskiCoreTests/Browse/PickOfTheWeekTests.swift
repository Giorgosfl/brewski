import Foundation
import Testing

@testable import BrewskiCore

@Suite struct PickOfTheWeekTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }

    private let everything = CatalogContents(items: PickOfTheWeek.all.map {
        CatalogItem(kind: $0.id.kind, token: $0.id.token, displayName: $0.id.token)
    })

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func picks(_ date: Date, count: Int = 1, in contents: CatalogContents? = nil) -> [Pick] {
        PickOfTheWeek.picks(on: date, count: count, in: contents ?? everything, calendar: Self.calendar)
    }

    @Test func theListIsInOrder() {
        #expect(PickOfTheWeek.all.count >= 60)
        #expect(Set(PickOfTheWeek.all.map(\.id)).count == PickOfTheWeek.all.count)
        for pick in PickOfTheWeek.all {
            #expect(pick.reason.count > 30 && pick.reason.count < 90)
            #expect(pick.reason.last == ".")
        }
    }

    @Test func changesOnMondayAndOnlyThen() {
        // 28 December 2026 is a Monday.
        let monday = picks(date(2026, 12, 28, hour: 0, minute: 1))
        #expect(picks(date(2026, 12, 27, hour: 23, minute: 59)) != monday)
        #expect(picks(date(2027, 1, 3, hour: 23, minute: 59)) == monday)
        #expect(picks(date(2027, 1, 4, hour: 0, minute: 1)) != monday)
        // Across the day on which the clock changes, too.
        #expect(picks(date(2027, 3, 22)) == picks(date(2027, 3, 28, hour: 23)))
        #expect(picks(date(2027, 3, 28, hour: 23)) != picks(date(2027, 3, 29)))
    }

    @Test func everythingHasItsTurn() {
        let start = date(2026, 1, 5)
        let seen = (0..<PickOfTheWeek.all.count).compactMap { week in
            picks(Self.calendar.date(byAdding: .day, value: 7 * week, to: start)!).first
        }
        #expect(Set(seen).count == PickOfTheWeek.all.count)
    }

    @Test func theNextOnesAreThoseOfTheWeeksAfter() {
        let three = picks(date(2026, 6, 1), count: 3)
        #expect(three.count == 3)
        #expect(three[1] == picks(date(2026, 6, 8)).first)
        #expect(three[2] == picks(date(2026, 6, 15)).first)
    }

    @Test func leavesOutWhatIsGoneOrGoing() {
        let day = date(2026, 6, 1)
        let three = picks(day, count: 3)
        let changed = CatalogContents(items: everything.items.compactMap { item in
            if item.id == three[0].id { return nil }
            if item.id == three[1].id { return CatalogItem.app(item.token, isGoing: true) }
            return item
        })
        #expect(picks(day, in: changed) == [three[2]])
        // The others keep their week.
        #expect(picks(date(2026, 6, 15), in: changed) == [three[2]])
        #expect(picks(day, in: CatalogContents()).isEmpty)
    }

    @Test(arguments: [0.0, -5_000_000_000, 90_000_000_000]) func strangeDatesStillHaveOne(seconds: Double) {
        #expect(picks(Date(timeIntervalSince1970: seconds)).count == 1)
    }

    @Test func goodStartsAreThreeOfBoth() {
        #expect(PickOfTheWeek.goodStarts(in: CatalogContents(items: SampleCatalog.items)).map(\.token) == ["firefox", "git"])
        let starts = PickOfTheWeek.goodStarts(in: CatalogContents(items: [
            .app("firefox", isGoing: true), .app("vlc"), .app("libreoffice"), .app("bitwarden"), .app("keka"), .tool("git"),
        ]))
        #expect(starts.map(\.token) == ["vlc", "libreoffice", "bitwarden", "git"])
    }
}
