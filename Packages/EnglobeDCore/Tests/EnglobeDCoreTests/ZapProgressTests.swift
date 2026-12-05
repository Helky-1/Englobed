import Foundation
import Testing
@testable import EnglobeDCore

@Test func zapFractionBounds() {
    let start = Date(timeIntervalSince1970: 1_000)
    let end = Date(timeIntervalSince1970: 1_600)
    #expect(ZapProgress.fraction(start: start, end: end, now: start.addingTimeInterval(-10)) == 0)
    #expect(ZapProgress.fraction(start: start, end: end, now: start) == 0)
    #expect(ZapProgress.fraction(start: start, end: end, now: end) == 1)
    #expect(ZapProgress.fraction(start: start, end: end, now: end.addingTimeInterval(30)) == 1)
    let mid = ZapProgress.fraction(start: start, end: end, now: start.addingTimeInterval(300))
    #expect(abs(mid - 0.5) < 0.000_001)
    #expect(ZapProgress.fraction(start: end, end: start, now: end) == 0)
    #expect(ZapProgress.fraction(start: start, end: start, now: start.addingTimeInterval(10)) == 0)
}

@Test func zapRemainingMinutesCeilsAndNeverNegative() {
    let end = Date(timeIntervalSince1970: 10_000)
    #expect(ZapProgress.remainingMinutes(end: end, now: end) == 0)
    #expect(ZapProgress.remainingMinutes(end: end, now: end.addingTimeInterval(30)) == 0)
    #expect(ZapProgress.remainingMinutes(end: end, now: end.addingTimeInterval(-1)) == 1)
    #expect(ZapProgress.remainingMinutes(end: end, now: end.addingTimeInterval(-60)) == 1)
    #expect(ZapProgress.remainingMinutes(end: end, now: end.addingTimeInterval(-61)) == 2)
    #expect(ZapProgress.remainingMinutes(end: end, now: end.addingTimeInterval(-120)) == 2)
}

@Test func zapPhaseLabelMapsKeys() {
    #expect(ZapPhaseLabel.text(for: .idle) == nil)
    #expect(ZapPhaseLabel.text(for: .releasing(secondsLeft: 2)) == "Libération de la connexion…")
    #expect(ZapPhaseLabel.text(for: .connecting) == "Connexion…")
    #expect(ZapPhaseLabel.text(for: .buffering) == "Mise en mémoire tampon…")
    #expect(ZapPhaseLabel.text(for: .reconnecting(attempt: 2, total: 4)) == "Reconnexion…")
}

@Test func zapNeighborIndicesWrap() {
    #expect(ZapNeighbors.indices(count: 0, current: 0) == nil)
    #expect(ZapNeighbors.indices(count: 1, current: 0) == nil)
    #expect(ZapNeighbors.indices(count: 3, current: -1) == nil)
    #expect(ZapNeighbors.indices(count: 3, current: 3) == nil)

    let twoStart = ZapNeighbors.indices(count: 2, current: 0)
    #expect(twoStart?.previous == 1)
    #expect(twoStart?.next == 1)
    let twoEnd = ZapNeighbors.indices(count: 2, current: 1)
    #expect(twoEnd?.previous == 0)
    #expect(twoEnd?.next == 0)

    let threeStart = ZapNeighbors.indices(count: 3, current: 0)
    #expect(threeStart?.previous == 2)
    #expect(threeStart?.next == 1)
    let threeMid = ZapNeighbors.indices(count: 3, current: 1)
    #expect(threeMid?.previous == 0)
    #expect(threeMid?.next == 2)
    let threeEnd = ZapNeighbors.indices(count: 3, current: 2)
    #expect(threeEnd?.previous == 1)
    #expect(threeEnd?.next == 0)
}
