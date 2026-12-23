import Testing
@testable import YouTubeMusicKit

@Test func queueGenerationRejectsStaleAndCancelledCompletions() {
    var generation = YouTubeMusicQueueGeneration()
    let first = generation.next()
    let second = generation.next()

    #expect(first != second)
    #expect(!generation.accepts(first, isCancelled: false))
    #expect(generation.accepts(second, isCancelled: false))
    #expect(!generation.accepts(second, isCancelled: true))
    #expect(!generation.accepts(0, isCancelled: false))
}
