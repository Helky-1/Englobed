import Foundation
import Testing
@testable import YouTubeKit

@Test func parsesCaptionTracksInSourceOrder() {
    let answer: [String: Any] = [
        "captions": [
            "playerCaptionsTracklistRenderer": [
                "captionTracks": [
                    [
                        "id": "en",
                        "languageCode": "en",
                        "name": ["simpleText": "English"],
                        "baseUrl": "https://media.example/captions/en?v=abc",
                    ],
                    [
                        "id": "fr.asr",
                        "languageCode": "fr",
                        "name": [
                            "runs": [
                                ["text": "French "],
                                ["text": "(auto)"],
                            ],
                        ],
                        "kind": "asr",
                        "baseUrl": "https://media.example/captions/fr?v=abc",
                    ],
                ],
            ],
        ],
    ]

    let tracks = YouTubeCaptionParser.tracks(from: answer)

    #expect(tracks.count == 2)
    #expect(tracks[0].id == "en")
    #expect(tracks[0].languageCode == "en")
    #expect(tracks[0].name == "English")
    #expect(tracks[0].url.absoluteString == "https://media.example/captions/en?v=abc")
    #expect(!tracks[0].isAutomatic)
    #expect(tracks[1].id == "fr.asr")
    #expect(tracks[1].name == "French (auto)")
    #expect(tracks[1].kind == "asr")
    #expect(tracks[1].isAutomatic)
}

@Test func captionParserRejectsMalformedTracks() {
    let answer: [String: Any] = [
        "captions": [
            "playerCaptionsTracklistRenderer": [
                "captionTracks": [
                    ["languageCode": "en", "name": ["simpleText": "Missing URL"]],
                    ["baseUrl": "https://media.example/missing-language"],
                    ["languageCode": "fr", "baseUrl": "ftp://media.example/invalid-scheme"],
                    ["languageCode": "de", "baseUrl": "https://media.example/captions/de"],
                ],
            ],
        ],
    ]

    let tracks = YouTubeCaptionParser.tracks(from: answer)

    #expect(tracks.count == 1)
    #expect(tracks[0].id == "de")
    #expect(tracks[0].languageCode == "de")
    #expect(tracks[0].name == "de")
    #expect(tracks[0].kind == nil)
}

@Test func captionParserReturnsEmptyWhenMetadataIsMissing() {
    #expect(YouTubeCaptionParser.tracks(from: [:]).isEmpty)
    #expect(YouTubeCaptionParser.tracks(from: ["captions": [:]]).isEmpty)
}
