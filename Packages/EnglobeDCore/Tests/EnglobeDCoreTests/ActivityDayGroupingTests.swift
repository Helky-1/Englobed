import Foundation
import Testing
@testable import EnglobeDCore

private struct Entry {
    let key: String
    let date: Date?
}

private func gregorianGMT() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}

@Test func groupsByCalendarDayKeepingFirstOccurrencePerKey() {
    let calendar = gregorianGMT()
    let day1 = Date(timeIntervalSince1970: 86_400)
    let day1Later = Date(timeIntervalSince1970: 86_400 + 3_600)
    let day2 = Date(timeIntervalSince1970: 2 * 86_400)
    let elements = [
        Entry(key: "a", date: day1),
        Entry(key: "b", date: day1Later),
        Entry(key: "a", date: day1Later),
        Entry(key: "c", date: day2),
        Entry(key: "d", date: nil),
    ]

    let groups = ActivityDayGrouping.grouped(
        elements, day: { $0.date }, key: { $0.key }, calendar: calendar
    )

    #expect(groups.count == 3)
    #expect(groups[0].day == calendar.startOfDay(for: day1))
    #expect(groups[0].elements.map(\.key) == ["a", "b"])
    #expect(groups[1].day == calendar.startOfDay(for: day2))
    #expect(groups[1].elements.map(\.key) == ["c"])
    #expect(groups[2].day == nil)
    #expect(groups[2].elements.map(\.key) == ["d"])
}

@Test func sameKeyInDifferentDaysKeepsBothDays() {
    let calendar = gregorianGMT()
    let elements = [
        Entry(key: "a", date: Date(timeIntervalSince1970: 86_400)),
        Entry(key: "a", date: Date(timeIntervalSince1970: 2 * 86_400)),
    ]

    let groups = ActivityDayGrouping.grouped(
        elements, day: { $0.date }, key: { $0.key }, calendar: calendar
    )

    #expect(groups.count == 2)
    #expect(groups[0].elements.map(\.key) == ["a"])
    #expect(groups[1].elements.map(\.key) == ["a"])
}

@Test func handlesEmptyAndUndatedOnly() {
    let calendar = gregorianGMT()
    #expect(
        ActivityDayGrouping.grouped(
            [Entry](), day: { $0.date }, key: { $0.key }, calendar: calendar
        ).isEmpty
    )
    let groups = ActivityDayGrouping.grouped(
        [Entry(key: "x", date: nil), Entry(key: "y", date: nil)],
        day: { $0.date }, key: { $0.key }, calendar: calendar
    )
    #expect(groups.count == 1)
    #expect(groups[0].day == nil)
    #expect(groups[0].elements.map(\.key) == ["x", "y"])
}
