import Foundation
import Testing
@testable import IPTVKit

@Test func m3uParserReadsExtinfAndGroups() {
    let text = """
    #EXTM3U
    #EXTINF:-1 tvg-id="tf1.fr" tvg-logo="http://logo/tf1.png" group-title="FR",TF1
    http://cdn.example/tf1.m3u8
    #EXTINF:-1 group-title="FR",France 2
    http://cdn.example/f2.ts
    #EXTINF:-1 group-title="Sport",beIN
    http://cdn.example/bein.m3u8
    """
    let channels = M3UParser.parse(text)
    #expect(channels.count == 3)
    #expect(channels[0].id == "tf1.fr")
    #expect(channels[0].name == "TF1")
    #expect(channels[0].logoURL?.absoluteString == "http://logo/tf1.png")
    #expect(channels[0].groupTitle == "FR")
    let groups = M3UParser.groups(from: channels)
    #expect(groups.map(\.name) == ["FR", "Sport"])
}

@Test func credentialsCompleteness() {
    var xtream = IPTVCredentials(kind: .xtream, baseURL: "http://x:8080", username: "u", password: "p")
    #expect(xtream.isComplete)
    xtream.password = ""
    #expect(!xtream.isComplete)
    let m3u = IPTVCredentials(kind: .m3u, playlistURL: "http://x/list.m3u")
    #expect(m3u.isComplete)
}

@Test func livePlaybackURLBuildsHLS() async throws {
    let creds = IPTVCredentials(kind: .xtream, baseURL: "http://portal.example:8080", username: "alice", password: "secret")
    let client = XtreamClient(credentials: creds)
    let url = try await client.livePlaybackURL(streamId: "42", hls: true)
    #expect(url.absoluteString == "http://portal.example:8080/live/alice/secret/42.m3u8")
    let ts = try await client.livePlaybackURL(streamId: "42", hls: false)
    #expect(ts.path.hasSuffix("/live/alice/secret/42.ts"))
}
