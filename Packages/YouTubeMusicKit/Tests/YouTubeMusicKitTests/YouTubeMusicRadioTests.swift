import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

private let radioVideo1 = "dQw4w9WgXcQ"
private let radioVideo2 = "abcdefghijk"
private let radioVideo3 = "lmnopqrstuv"

private func radioVideo(_ id: String) -> [String: Any] {
    [
        "playlistPanelVideoRenderer": [
            "videoId": id,
            "title": ["runs": [["text": "Song \(id)"]]],
            "longBylineText": ["runs": [["text": "Artist"]]],
            "lengthSeconds": "180",
            "thumbnail": ["thumbnails": []],
        ],
    ]
}

private func radioToken(_ token: String, endpoint: Bool = false) -> [String: Any] {
    let renderer: [String: Any]
    if endpoint {
        renderer = [
            "continuationEndpoint": [
                "commandExecutorCommand": [
                    "commands": [["continuationCommand": ["token": token]]],
                ],
            ],
        ]
    } else {
        renderer = ["nextContinuationData": ["continuation": token]]
    }
    return ["continuationItemRenderer": renderer]
}

private func radioInitialAnswer() -> [String: Any] {
    [
        "queueDatas": [[
            "content": [
                "playlistPanelRenderer": [
                    "contents": [radioVideo(radioVideo1), radioToken("token-1")],
                ],
            ],
        ]],
    ]
}

private func radioSecondAnswer() -> [String: Any] {
    [
        "onResponseReceivedActions": [[
            "appendContinuationItemsAction": [
                "continuationItems": [
                    radioVideo(radioVideo2),
                    radioVideo(radioVideo1),
                    radioToken("token-2", endpoint: true),
                ],
            ],
        ]],
    ]
}

private func radioThirdAnswer() -> [String: Any] {
    [
        "continuationContents": [
            "playlistPanelContinuationRenderer": [
                "contents": [radioVideo(radioVideo3), radioToken("token-1")],
            ],
        ],
    ]
}

@Test func watchQueueParserReadsPanelAndContinuationTokens() {
    let initial = YouTubeMusicParser.watchQueuePage(from: radioInitialAnswer())
    #expect(initial.songs.map(\.videoID.rawValue) == [radioVideo1])
    #expect(initial.continuation == "token-1")

    let second = YouTubeMusicParser.watchQueuePage(from: radioSecondAnswer())
    #expect(second.songs.map(\.videoID.rawValue) == [radioVideo2, radioVideo1])
    #expect(second.continuation == "token-2")

    let third = YouTubeMusicParser.watchQueuePage(from: radioThirdAnswer())
    #expect(third.songs.map(\.videoID.rawValue) == [radioVideo3])
    #expect(third.continuation == "token-1")
}

@Test func radioClientBoundsPagesDeduplicatesAndStopsRepeatedTokens() async throws {
    let http = MockHTTP([
        .json(json(radioInitialAnswer())),
        .json(json(radioSecondAnswer())),
        .json(json(radioThirdAnswer())),
    ])
    let client = YouTubeMusicClient(http: http)

    let page = try await client.watchQueuePage(
        videoID: YouTubeVideoID(radioVideo1)!,
        maximumSongs: 100,
        maximumContinuationPages: 5
    )

    #expect(page.songs.map(\.videoID.rawValue) == [radioVideo1, radioVideo2, radioVideo3])
    #expect(page.continuation == nil)
    let requests = await http.recordedRequests()
    #expect(requests.count == 3)
    let secondBody = try JSONSerialization.jsonObject(with: requests[1].httpBody!) as! [String: Any]
    let thirdBody = try JSONSerialization.jsonObject(with: requests[2].httpBody!) as! [String: Any]
    #expect(secondBody["continuation"] as? String == "token-1")
    #expect(thirdBody["continuation"] as? String == "token-2")
}

@Test func radioClientHonorsSongAndPageLimits() async throws {
    let http = MockHTTP([
        .json(json(radioInitialAnswer())),
        .json(json(radioSecondAnswer())),
    ])
    let client = YouTubeMusicClient(http: http)

    let page = try await client.watchQueuePage(
        videoID: YouTubeVideoID(radioVideo1)!,
        maximumSongs: 2,
        maximumContinuationPages: 5
    )

    #expect(page.songs.map(\.videoID.rawValue) == [radioVideo1, radioVideo2])
    let requests = await http.recordedRequests()
    #expect(requests.count == 2)

    let pageLimitedHTTP = MockHTTP([
        .json(json(radioInitialAnswer())),
        .json(json(radioSecondAnswer())),
    ])
    let pageLimitedClient = YouTubeMusicClient(http: pageLimitedHTTP)
    let pageLimited = try await pageLimitedClient.watchQueuePage(
        videoID: YouTubeVideoID(radioVideo1)!,
        maximumSongs: 100,
        maximumContinuationPages: 1
    )
    #expect(pageLimited.songs.map(\.videoID.rawValue) == [radioVideo1, radioVideo2])
    #expect(pageLimited.continuation == "token-2")
    let pageLimitedRequests = await pageLimitedHTTP.recordedRequests()
    #expect(pageLimitedRequests.count == 2)
}

@Test func radioPolicyClampsLimitsAndRejectsInvalidContinuations() {
    #expect(YouTubeMusicRadioPolicy.normalizedMaximumSongs(0) == 1)
    #expect(YouTubeMusicRadioPolicy.normalizedMaximumSongs(999) == 250)
    #expect(YouTubeMusicRadioPolicy.normalizedMaximumPages(-1) == 0)
    #expect(YouTubeMusicRadioPolicy.normalizedMaximumPages(999) == 5)
    #expect(YouTubeMusicRadioPolicy.shouldContinue(
        pageCount: 0,
        songCount: 1,
        maximumSongs: 100,
        maximumContinuationPages: 2,
        token: "token",
        seenTokens: []
    ))
    #expect(!YouTubeMusicRadioPolicy.shouldContinue(
        pageCount: 0,
        songCount: 1,
        maximumSongs: 100,
        maximumContinuationPages: 2,
        token: "token",
        seenTokens: ["token"]
    ))
    #expect(!YouTubeMusicRadioPolicy.shouldContinue(
        pageCount: 0,
        songCount: 1,
        maximumSongs: 100,
        maximumContinuationPages: 2,
        token: String(repeating: "x", count: 4_097),
        seenTokens: []
    ))
}

@Test func prefetchPolicyRequiresOptInAndANewPlayableOccurrence() {
    #expect(YouTubeMusicPrefetchPolicy.shouldPrefetch(
        isEnabled: true,
        isMusicPlayback: true,
        isPlayable: true,
        locationType: "File",
        candidateQueueEntryID: "next",
        currentQueueEntryID: "current"
    ))
    #expect(!YouTubeMusicPrefetchPolicy.shouldPrefetch(
        isEnabled: false,
        isMusicPlayback: true,
        isPlayable: true,
        locationType: "File",
        candidateQueueEntryID: "next",
        currentQueueEntryID: "current"
    ))
    #expect(!YouTubeMusicPrefetchPolicy.shouldPrefetch(
        isEnabled: true,
        isMusicPlayback: true,
        isPlayable: true,
        locationType: "Virtual",
        candidateQueueEntryID: "next",
        currentQueueEntryID: "current"
    ))
    #expect(!YouTubeMusicPrefetchPolicy.shouldPrefetch(
        isEnabled: true,
        isMusicPlayback: true,
        isPlayable: true,
        locationType: "File",
        candidateQueueEntryID: "current",
        currentQueueEntryID: "current"
    ))
}
