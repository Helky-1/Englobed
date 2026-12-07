import Foundation
import Testing
@testable import EnglobeDCore

@Test func playbackEndDateFromRemaining() {
    let now = Date(timeIntervalSince1970: 1_000)
    let end = PlaybackEndTime.endDate(remainingSeconds: 125, now: now)
    #expect(end == now.addingTimeInterval(125))
}

@Test func playbackEndDateNilWhenNoRemaining() {
    let now = Date(timeIntervalSince1970: 1_000)
    #expect(PlaybackEndTime.endDate(remainingSeconds: 0, now: now) == nil)
    #expect(PlaybackEndTime.endDate(remainingSeconds: -5, now: now) == nil)
    #expect(PlaybackEndTime.endDate(remainingSeconds: .nan, now: now) == nil)
    #expect(PlaybackEndTime.endDate(remainingSeconds: .infinity, now: now) == nil)
}
