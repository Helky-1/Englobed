import Testing
@testable import EnglobeDCore

@Test func gateBlocksWithinCooldown() {
    #expect(InteractionGate.shouldAccept(lastAcceptedAt: nil, now: 10))
    #expect(!InteractionGate.shouldAccept(lastAcceptedAt: 10, now: 10.2, cooldown: 0.45))
    #expect(InteractionGate.shouldAccept(lastAcceptedAt: 10, now: 10.5, cooldown: 0.45))
}

@Test func acceptingUpdatesStamp() {
    let first = InteractionGate.accepting(lastAcceptedAt: nil, now: 1)
    #expect(first.accepted)
    #expect(first.nextStamp == 1)
    let blocked = InteractionGate.accepting(lastAcceptedAt: 1, now: 1.1, cooldown: 0.45)
    #expect(!blocked.accepted)
    #expect(blocked.nextStamp == 1)
}
