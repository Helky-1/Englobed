import Foundation
import Testing
@testable import YouTubeKit

@Test func parsesVideoDetailsAndPublicationDate() {
    let answer: [String: Any] = [
        "videoDetails": [
            "videoId": "dQw4w9WgXcQ",
            "title": "Video title",
            "lengthSeconds": "225",
            "channelId": "channel-id",
            "shortDescription": "First line\nSecond line",
            "thumbnail": [
                "thumbnails": [
                    ["url": "https://i.ytimg.com/small.jpg"],
                    ["url": "https://i.ytimg.com/large.jpg"],
                ],
            ],
            "viewCount": "123456",
            "author": "Channel name",
        ],
        "microformat": [
            "playerMicroformatRenderer": [
                "publishDate": "2024-03-01",
            ],
        ],
    ]

    let details = YouTubeVideoDetailsParser.details(from: answer)

    #expect(details?.videoID.rawValue == "dQw4w9WgXcQ")
    #expect(details?.title == "Video title")
    #expect(details?.channelName == "Channel name")
    #expect(details?.channelID == "channel-id")
    #expect(details?.description == "First line\nSecond line")
    #expect(details?.viewCount == 123_456)
    #expect(details?.durationSeconds == 225)
    #expect(details?.publishedAt == Date(timeIntervalSince1970: 1_709_251_200))
    #expect(details?.thumbnailURL == "https://i.ytimg.com/large.jpg")
}

@Test func videoDetailsUsesUploadDateAndAllowsMissingMetadata() {
    let answer: [String: Any] = [
        "videoDetails": [
            "videoId": "dQw4w9WgXcQ",
            "title": "Video title",
            "shortDescription": "  ",
            "viewCount": 42,
        ],
        "microformat": [
            "playerMicroformatRenderer": [
                "uploadDate": "2020-01-02T03:04:05Z",
            ],
        ],
    ]

    let details = YouTubeVideoDetailsParser.details(from: answer)

    #expect(details?.description == nil)
    #expect(details?.channelName == nil)
    #expect(details?.channelID == nil)
    #expect(details?.durationSeconds == nil)
    #expect(details?.thumbnailURL == nil)
    #expect(details?.viewCount == 42)
    #expect(details?.publishedAt == Date(timeIntervalSince1970: 1_577_934_245))
}

@Test func videoDetailsRejectsMissingIdentityOrTitle() {
    #expect(YouTubeVideoDetailsParser.details(from: [:]) == nil)
    #expect(YouTubeVideoDetailsParser.details(from: [
        "videoDetails": ["videoId": "invalid", "title": "Title"],
    ]) == nil)
    #expect(YouTubeVideoDetailsParser.details(from: [
        "videoDetails": ["videoId": "dQw4w9WgXcQ", "title": "  "],
    ]) == nil)
}

@Test func liveDetectionDistinguishesCurrentAndCompletedBroadcasts() {
    #expect(YouTubeVideoDetailsParser.isLive(from: [
        "videoDetails": [
            "isLive": true,
            "isLiveContent": true,
            "lengthSeconds": "0",
        ],
    ]))
    #expect(!YouTubeVideoDetailsParser.isLive(from: [
        "videoDetails": [
            "isLive": false,
            "isLiveContent": true,
            "lengthSeconds": "3600",
        ],
    ]))
    #expect(YouTubeVideoDetailsParser.isLive(from: [
        "videoDetails": [
            "isLiveContent": true,
            "lengthSeconds": "0",
        ],
    ]))
    #expect(!YouTubeVideoDetailsParser.isLive(from: [
        "videoDetails": [
            "isLiveContent": true,
            "lengthSeconds": "3600",
        ],
    ]))
}
