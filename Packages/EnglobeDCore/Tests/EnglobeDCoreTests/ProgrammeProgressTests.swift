import Foundation
import Testing
@testable import EnglobeDCore

@Test func programmeFractionBeforeMidAfterAndBadSpan() {
    let start = Date(timeIntervalSince1970: 1_000)
    let end = Date(timeIntervalSince1970: 1_600)

    #expect(ProgrammeProgress.fraction(start: start, end: end, now: start.addingTimeInterval(-10)) == 0)
    #expect(ProgrammeProgress.fraction(start: start, end: end, now: start) == 0)

    let mid = ProgrammeProgress.fraction(start: start, end: end, now: start.addingTimeInterval(300))
    #expect(abs(mid - 0.5) < 0.000_001)

    #expect(ProgrammeProgress.fraction(start: start, end: end, now: end) == 1)
    #expect(ProgrammeProgress.fraction(start: start, end: end, now: end.addingTimeInterval(30)) == 1)

    #expect(ProgrammeProgress.fraction(start: end, end: start, now: end) == 0)
    #expect(ProgrammeProgress.fraction(start: start, end: start, now: start.addingTimeInterval(10)) == 0)
}

@Test func programmeMinutesLeftCeilsAndNeverNegative() {
    let end = Date(timeIntervalSince1970: 10_000)

    #expect(ProgrammeProgress.minutesLeft(end: end, now: end) == 0)
    #expect(ProgrammeProgress.minutesLeft(end: end, now: end.addingTimeInterval(30)) == 0)
    #expect(ProgrammeProgress.minutesLeft(end: end, now: end.addingTimeInterval(-1)) == 1)
    #expect(ProgrammeProgress.minutesLeft(end: end, now: end.addingTimeInterval(-59)) == 1)
    #expect(ProgrammeProgress.minutesLeft(end: end, now: end.addingTimeInterval(-60)) == 1)
    #expect(ProgrammeProgress.minutesLeft(end: end, now: end.addingTimeInterval(-61)) == 2)
}
