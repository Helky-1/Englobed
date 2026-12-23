import Testing
@testable import YouTubeKit

private let recentTestIDs = [
    "dQw4w9WgXcQ",
    "IVT3FcNtH1A",
    "G_ubF-FALIw",
    "abcdefghijk",
    "ABCDEFGHIJK",
    "12345678901",
    "aaaaaaaaaaa",
    "bbbbbbbbbbb",
    "ccccccccccc",
].map { YouTubeVideoID($0)! }

@Test func recentsValidateAndDeduplicateIDs() {
    let ids = YouTubeRecents.validatedIDs(from: [
        "invalid",
        recentTestIDs[0].rawValue,
        recentTestIDs[0].rawValue,
        recentTestIDs[1].rawValue,
        "",
        recentTestIDs[2].rawValue,
    ])

    #expect(ids == Array(recentTestIDs.prefix(3)))
}

@Test func recentsRememberNewIDAndApplyLimit() {
    let initial = recentTestIDs.prefix(8).map(\.rawValue)

    let ids = YouTubeRecents.remembering(recentTestIDs[8], in: initial)

    #expect(ids.count == YouTubeRecents.limit)
    #expect(ids.first == recentTestIDs[8])
    #expect(ids == [recentTestIDs[8]] + Array(recentTestIDs.prefix(7)))
    #expect(!ids.contains(recentTestIDs[7]))
}

@Test func recentsMoveExistingIDToFrontWithoutDuplicate() {
    let initial = recentTestIDs.prefix(8).map(\.rawValue)

    let ids = YouTubeRecents.remembering(recentTestIDs[3], in: initial)

    #expect(ids.count == YouTubeRecents.limit)
    #expect(ids.first == recentTestIDs[3])
    #expect(ids.filter { $0 == recentTestIDs[3] }.count == 1)
    #expect(Set(ids).count == ids.count)
}

@Test func recentsApplyReducedAndIncreasedLimitsWithoutReordering() {
    let rawIDs = recentTestIDs.map(\.rawValue)
    #expect(YouTubeRecents.validatedIDs(from: rawIDs, limit: 5) == Array(recentTestIDs.prefix(5)))

    let remembered = YouTubeRecents.remembering(
        recentTestIDs[8],
        in: recentTestIDs.prefix(8).map(\.rawValue),
        limit: 9
    )
    #expect(remembered.count == 9)
    #expect(remembered.first == recentTestIDs[8])
    #expect(Array(remembered.dropFirst()) == Array(recentTestIDs.prefix(8)))
}
