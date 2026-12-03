import Foundation
import Testing
@testable import TwitchKit

@Test func streamThumbnailAppliesCacheBustQuery() throws {
    let stream = TwitchStreamDTO(
        id: "42",
        userID: "1",
        userLogin: "gotaga",
        userName: "Gotaga",
        title: "ranked",
        thumbnailURL: "https://static-cdn.jtvnw.net/previews-ttv/live_user_gotaga-{width}x{height}.jpg"
    )

    let plain = try #require(stream.thumbnail(width: 640, height: 360))
    #expect(plain.absoluteString.contains("640x360"))
    #expect(URLComponents(url: plain, resolvingAgainstBaseURL: false)?.queryItems == nil)

    let busted = try #require(stream.thumbnail(width: 640, height: 360, cacheBust: "42-1700000000"))
    let items = URLComponents(url: busted, resolvingAgainstBaseURL: false)?.queryItems ?? []
    #expect(items.contains(where: { $0.name == "t" && $0.value == "42-1700000000" }))
}
