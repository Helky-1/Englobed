import Foundation
import Testing
@testable import YouTubeKit

@Test func parsesAudioTracksInSourceOrder() {
    let streaming: [String: Any] = [
        "adaptiveFormats": [
            [
                "itag": 140,
                "bitrate": 130_000,
                "mimeType": "audio/mp4; codecs=\"mp4a.40.2\"",
                "url": "https://media.example/audio/en?signature=a%2Bb",
                "audioTrack": [
                    "id": "en-US.4",
                    "displayName": "English",
                    "audioIsDefault": true,
                ],
            ],
            [
                "itag": 251,
                "averageBitrate": 160_000,
                "mimeType": "audio/webm; codecs=\"opus\"",
                "signatureCipher": "cipher=abc",
                "audioTrack": [
                    "id": "fr.2",
                    "displayName": "French",
                    "audioIsDefault": false,
                ],
            ],
        ],
    ]

    let tracks = YouTubeAudioParser.tracks(from: streaming)

    #expect(tracks.count == 2)
    #expect(tracks[0].id == "en-US.4")
    #expect(tracks[0].languageCode == "en-US")
    #expect(tracks[0].name == "English")
    #expect(tracks[0].isDefault)
    #expect(tracks[0].itag == 140)
    #expect(tracks[0].bitrate == 130_000)
    #expect(tracks[0].mimeType == "audio/mp4; codecs=\"mp4a.40.2\"")
    #expect(tracks[0].url?.absoluteString == "https://media.example/audio/en?signature=a%2Bb")
    #expect(tracks[1].languageCode == "fr")
    #expect(tracks[1].name == "French")
    #expect(!tracks[1].isDefault)
    #expect(tracks[1].bitrate == 160_000)
    #expect(tracks[1].url == nil)
}

@Test func audioParserRejectsMalformedTracksAndUsesFallbacks() {
    let streaming: [String: Any] = [
        "adaptiveFormats": [
            ["itag": 140],
            ["audioTrack": ["displayName": "Missing ID"]],
            ["audioTrack": ["id": "", "displayName": "Empty ID"]],
            [
                "audioTrack": ["id": "de.1"],
                "url": "ftp://media.example/invalid-scheme",
            ],
        ],
    ]

    let tracks = YouTubeAudioParser.tracks(from: streaming)

    #expect(tracks.count == 1)
    #expect(tracks[0].id == "de.1")
    #expect(tracks[0].languageCode == "de")
    #expect(tracks[0].name == "de")
    #expect(!tracks[0].isDefault)
    #expect(tracks[0].itag == nil)
    #expect(tracks[0].bitrate == nil)
    #expect(tracks[0].mimeType == nil)
    #expect(tracks[0].url == nil)
}

@Test func audioParserReturnsEmptyWhenMetadataIsMissing() {
    #expect(YouTubeAudioParser.tracks(from: [:]).isEmpty)
    #expect(YouTubeAudioParser.tracks(from: ["adaptiveFormats": []]).isEmpty)
}
