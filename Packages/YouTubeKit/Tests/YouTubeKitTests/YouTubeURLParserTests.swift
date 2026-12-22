import Foundation
import Testing
@testable import YouTubeKit

@Test func acceptsBareIDAndCommonYouTubeLinks() {
    let expected = YouTubeVideoID("dQw4w9WgXcQ")
    #expect(expected != nil)

    let values = [
        "dQw4w9WgXcQ",
        "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
        "https://youtu.be/dQw4w9WgXcQ",
        "youtu.be/dQw4w9WgXcQ",
        "https://www.youtube.com/shorts/dQw4w9WgXcQ",
        "https://www.youtube.com/embed/dQw4w9WgXcQ",
        "https://www.youtube.com/live/dQw4w9WgXcQ",
        "https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ",
    ]

    for value in values {
        #expect(YouTubeURLParser.videoID(from: value) == expected, "Failed for \(value)")
    }
}

@Test func distinguishesInvalidYouTubeFromOtherHosts() {
    #expect(
        YouTubeURLParser.classify("https://www.youtube.com/watch?v=short")
            == .invalidYouTube
    )
    #expect(
        YouTubeURLParser.classify("https://example.com/watch?v=dQw4w9WgXcQ")
            == .notYouTube
    )
    #expect(YouTubeURLParser.videoID(from:"dQw4w9WgXc!") == nil)
    #expect(YouTubeURLParser.isYouTubeURL("https://www.youtube.com/watch?v=short"))
    #expect(YouTubeVideoID("dQw4w9WgXcQ\n")?.rawValue == "dQw4w9WgXcQ")
}

@Test func rejectsLookalikeHostsAndInvalidIDs() {
    #expect(YouTubeURLParser.isYouTubeURL("https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ") == false)
    #expect(YouTubeURLParser.isYouTubeURL("https://notyoutu.be/dQw4w9WgXcQ") == false)
    #expect(YouTubeVideoID("dQw4w9WgXc") == nil)
    #expect(YouTubeVideoID("dQw4w9WgXcQQ") == nil)
    #expect(YouTubeVideoID("dQw4w9WgXcé") == nil)
}
