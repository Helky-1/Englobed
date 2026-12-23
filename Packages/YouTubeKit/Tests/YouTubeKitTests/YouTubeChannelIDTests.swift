import Foundation
import Testing
@testable import YouTubeKit

@Test func channelIDValidatesStableIdentifierAndCodableRoundTrip() throws {
    let raw = "UC" + String(repeating: "a", count: 22)
    let id = try #require(YouTubeChannelID(raw))
    let data = try JSONEncoder().encode(id)

    #expect(try JSONDecoder().decode(YouTubeChannelID.self, from: data) == id)
    #expect(YouTubeChannelID("UCshort") == nil)
    #expect(YouTubeChannelID("XX" + String(repeating: "a", count: 22)) == nil)
    #expect(YouTubeChannelID("UC" + String(repeating: "!", count: 22)) == nil)
}
