import Foundation
import Testing
@testable import EnglobeDCore

@Test func skipAccumulatorStartsFreshAndAddsWithinWindow() {
    let t0 = Date(timeIntervalSince1970: 1_000)
    let first = SkipAccumulator.accumulating(current: nil, delta: 10, now: t0)
    #expect(first.totalSeconds == 10)
    #expect(first.lastPressAt == t0)

    let t1 = t0.addingTimeInterval(0.5)
    let second = SkipAccumulator.accumulating(current: first, delta: 10, now: t1)
    #expect(second.totalSeconds == 20)
    #expect(second.lastPressAt == t1)

    let t2 = t1.addingTimeInterval(0.79)
    let third = SkipAccumulator.accumulating(current: second, delta: -10, now: t2)
    #expect(third.totalSeconds == 10)
}

@Test func skipAccumulatorResetsAfterWindow() {
    let t0 = Date(timeIntervalSince1970: 2_000)
    let first = SkipAccumulator.accumulating(current: nil, delta: 30, now: t0)
    let later = t0.addingTimeInterval(0.8)
    let next = SkipAccumulator.accumulating(current: first, delta: 10, now: later)
    #expect(next.totalSeconds == 10)
    #expect(next.lastPressAt == later)
}

@Test func skipAccumulatorVisibilityWindow() {
    let t0 = Date(timeIntervalSince1970: 3_000)
    let acc = SkipAccumulator(totalSeconds: 20, lastPressAt: t0)
    #expect(acc.isVisible(at: t0.addingTimeInterval(0.79)))
    #expect(acc.isVisible(at: t0.addingTimeInterval(0.8)) == false)
}
