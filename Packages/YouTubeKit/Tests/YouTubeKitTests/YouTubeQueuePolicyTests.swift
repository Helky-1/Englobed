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
