import Testing
@testable import StremioKit

@Test func youtubeReferencesNeverBecomeDirectMedia() {
    let id = "dQw4w9WgXcQ"
    let streams = [
        StremioStream(ytId: id),
        StremioStream(externalUrl: "https://www.youtube.com/watch?v=\(id)"),
        StremioStream(url: "https://youtu.be/\(id)"),
    ]

    for stream in streams {
        #expect(stream.hasYouTubeReference)
        #expect(stream.youtubeVideoID?.rawValue == id)
        #expect(stream.playbackURL == nil)
        #expect(!stream.isHTTPPlayable)
        #expect(stream.resolvingPlayback(baseURL: "https://addon.example").playbackURL == nil)
    }
}

@Test func malformedYouTubeReferenceCannotFallBackToHTMLPlayback() {
    let stream = StremioStream(externalUrl: "https://www.youtube.com/watch?v=short")
    #expect(stream.hasYouTubeReference)
    #expect(stream.youtubeVideoID == nil)
    #expect(stream.playbackURL == nil)

    let lookalike = StremioStream(
        externalUrl: "https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ"
    )
    #expect(!lookalike.hasYouTubeReference)
    #expect(lookalike.youtubeVideoID == nil)
}

@Test func youtubeStreamIdentityIncludesVideoID() {
    let first = StreamOption(
        addonID: "addon",
        addonName: "Addon",
        stream: StremioStream(title: "Same label", ytId: "aaaaaaaaaaa")
    )
    let second = StreamOption(
        addonID: "addon",
        addonName: "Addon",
        stream: StremioStream(title: "Same label", ytId: "bbbbbbbbbbb")
    )

    #expect(first.id != second.id)
    #expect(StreamList.deduplicated([first, second]).count == 2)
    #expect(StreamList.deduplicated([first, first]).count == 1)
}

@Test func youtubeURLFieldSharesIdentityAndRetainsMalformedURL() {
    let byID = StreamOption(
        addonID: "addon",
        addonName: "Addon",
        stream: StremioStream(title: "Same label", ytId: "aaaaaaaaaaa")
    )
    let byURL = StreamOption(
        addonID: "addon",
        addonName: "Addon",
        stream: StremioStream(url: "https://youtu.be/aaaaaaaaaaa", title: "Same label")
    )
    #expect(byID.id == byURL.id)

    let malformed = StreamOption(
        addonID: "addon",
        addonName: "Addon",
        stream: StremioStream(url: "https://www.youtube.com/watch?v=short", title: "Bad")
    )
    #expect(malformed.id.contains("watch?v=short"))
}
