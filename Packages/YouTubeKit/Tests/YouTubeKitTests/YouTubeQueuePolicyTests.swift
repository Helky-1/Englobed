import Testing
@testable import YouTubeKit

@Test func queuePolicyAdvancesAndGoesBackWithoutLosingUpcomingItems() {
    let forward = YouTubeQueuePolicy.transition(
        currentID: "a",
        queueIDs: ["b", "c"],
        historyIDs: [],
        nextID: "b"
    )
    #expect(forward == YouTubeQueueTransition(queueIDs: ["c"], historyIDs: ["a"]))

    let backward = YouTubeQueuePolicy.transition(
        currentID: "b",
        queueIDs: ["c"],
        historyIDs: ["a"],
        nextID: "a"
    )
    #expect(backward == YouTubeQueueTransition(queueIDs: ["b", "c"], historyIDs: []))
}

@Test func queuePolicyKeepsQueueForRecommendationsAndRejectsSameItem() {
    let recommendation = YouTubeQueuePolicy.transition(
        currentID: "a",
        queueIDs: ["b"],
        historyIDs: [],
        nextID: "recommendation"
    )
    #expect(recommendation == YouTubeQueueTransition(
        queueIDs: ["b"],
        historyIDs: ["a"]
    ))
    #expect(YouTubeQueuePolicy.transition(
        currentID: "a",
        queueIDs: ["b"],
        historyIDs: [],
        nextID: "a"
    ) == nil)
}

@Test func queuePolicyBoundsHistory() {
    let history = (0..<60).map { "old-\($0)" }
    let transition = YouTubeQueuePolicy.transition(
        currentID: "current",
        queueIDs: [],
        historyIDs: history,
        nextID: "next"
    )

    #expect(transition?.historyIDs.count == YouTubeQueuePolicy.maximumHistoryCount)
    #expect(transition?.historyIDs.first == "current")
    #expect(transition?.historyIDs.last == "old-48")
}

@Test func queuePolicyAppliesReducedLimitForwardAndBackward() {
    let history = (0..<60).map { "old-\($0)" }
    let forward = YouTubeQueuePolicy.transition(
        currentID: "current",
        queueIDs: ["next"],
        historyIDs: history,
        nextID: "next",
        historyLimit: 25
    )
    #expect(forward?.historyIDs.count == 25)
    #expect(forward?.historyIDs.first == "current")
    #expect(forward?.historyIDs.last == "old-23")

    let backward = YouTubeQueuePolicy.transition(
        currentID: "b",
        queueIDs: ["c"],
        historyIDs: ["a", "old", "older"],
        nextID: "a",
        historyLimit: 1
    )
    #expect(backward == YouTubeQueueTransition(queueIDs: ["b", "c"], historyIDs: ["old"]))
}
