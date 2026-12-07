import Testing
@testable import EnglobeDCore

@Test func zapPressDuringDebounceDoesNotReleaseSlot() {
    let idle = IPTVZapTurn()
    let first = idle.press()
    #expect(first.endPlayback == false)
    #expect(first.next.token == 1)
    #expect(first.next.slotOpened == false)

    let second = first.next.press()
    #expect(second.endPlayback == false)
    #expect(second.next.isCurrent(2))
    #expect(!second.next.isCurrent(1))
}

@Test func zapPressAfterSlotOpenedReleasesThenOnlyLatestCommits() {
    var turn = IPTVZapTurn().press().next
    let token = turn.token
    turn = turn.markSlotOpened(token: token)!
    #expect(turn.slotOpened)

    let superseded = turn.press()
    #expect(superseded.endPlayback)
    #expect(superseded.next.slotOpened == false)
    #expect(superseded.next.token == token &+ 1)
    #expect(superseded.next.markSlotOpened(token: token) == nil)
    #expect(superseded.next.finishCommit(token: token) == nil)

    let committed = superseded.next.markSlotOpened(token: superseded.next.token)!
    let steady = committed.finishCommit(token: committed.token)!
    #expect(steady.slotOpened == false)
    #expect(steady.press().endPlayback == false)
}

@Test func chainedZapPressesKeepASingleGeneration() {
    var turn = IPTVZapTurn()
    var releases = 0
    for _ in 0..<5 {
        let step = turn.press()
        if step.endPlayback { releases += 1 }
        turn = step.next
    }
    #expect(releases == 0)
    #expect(turn.token == 5)
    #expect(turn.isCurrent(5))
    #expect(!turn.isCurrent(4))
}
