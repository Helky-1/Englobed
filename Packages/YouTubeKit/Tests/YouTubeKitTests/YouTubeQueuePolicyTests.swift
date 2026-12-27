import Testing
@testable import YouTubeKit

@Test func queuePolicyInsertsPlayNextAndAppendsWithoutDuplicatingItems() {
    let playNext = YouTubeQueuePolicy.adding(
        itemID: "c",
        currentID: "a",
        queueIDs: ["b", "c"],
        historyIDs: ["old"],
        insertion: .playNext
    )
    #expect(playNext == YouTubeQueueTransition(queueIDs: ["c", "b"], historyIDs: ["old"]))

    let append = YouTubeQueuePolicy.adding(
        itemID: "b",
        currentID: "a",
        queueIDs: ["b", "c"],
        historyIDs: ["old"],
        insertion: .append
    )
    #expect(append == YouTubeQueueTransition(queueIDs: ["c", "b"], historyIDs: ["old"]))
}

@Test func queuePolicyRejectsCurrentAndEmptyItems() {
    #expect(YouTubeQueuePolicy.adding(
        itemID: "a",
        currentID: "a",
        queueIDs: [],
        historyIDs: [],
        insertion: .playNext
    ) == nil)
    #expect(YouTubeQueuePolicy.adding(
        itemID: "",
        currentID: "a",
        queueIDs: [],
        historyIDs: [],
        insertion: .append
    ) == nil)
}

@Test func queueRailPutsQueueBeforeRecommendationsAndDeduplicates() {
    let ids = YouTubeQueuePolicy.railIDs(
        currentID: "current",
        queueIDs: ["queued", "shared"],
        recommendationIDs: ["shared", "current", "suggestion", "last"],
        limit: 4
    )
    #expect(ids == ["queued", "shared", "suggestion", "last"])
    #expect(ids.first == "queued")
}

@Test func queueRailHonorsLimitAndRejectsInvalidInput() {
    #expect(YouTubeQueuePolicy.railIDs(
        currentID: "current",
        queueIDs: ["a", "b"],
        recommendationIDs: ["c"],
        limit: 2
    ) == ["a", "b"])
    #expect(YouTubeQueuePolicy.railIDs(
        currentID: "current",
        queueIDs: ["a"],
        recommendationIDs: [],
        limit: 0
    ).isEmpty)
    #expect(YouTubeQueuePolicy.railIDs(
        currentID: "",
        queueIDs: ["a"],
        recommendationIDs: []
    ).isEmpty)
}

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
