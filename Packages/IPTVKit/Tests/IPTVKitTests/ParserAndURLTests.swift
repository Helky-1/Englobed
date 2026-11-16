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

@Test func livePlaybackURLEncodesPathSegments() async throws {
    let creds = IPTVCredentials(
        kind: .xtream,
        baseURL: "http://portal.example:8080",
        username: "a/b",
        password: "p@ss"
    )
    let client = XtreamClient(credentials: creds)
    let url = try await client.livePlaybackURL(streamId: "7", hls: true)
    #expect(url.pathComponents.contains("a/b") || url.absoluteString.contains("a%2Fb"))
    #expect(url.lastPathComponent == "7.m3u8")
}

@Test func m3uReadsTvgURL() {
    let text = """
    #EXTM3U url-tvg="http://epg.example/guide.xml"
    #EXTINF:-1 tvg-id="tf1.fr",TF1
    http://cdn.example/tf1.m3u8
    """
    #expect(M3UParser.tvgURL(from: text)?.absoluteString == "http://epg.example/guide.xml")
}

@Test func xtreamResolvedBaseUsesServerInfo() {
    let info = XtreamAuthPayload.ServerInfo(
        url: "cdn.example.com",
        port: "8080",
        https_port: "443",
        server_protocol: "http"
    )
    let fallback = URL(string: "http://portal.example:80")!
    let resolved = XtreamClient.resolvedBase(from: info, fallback: fallback)
    #expect(resolved?.absoluteString == "http://cdn.example.com:8080")
}

@Test func xmltvParsesProgrammesAndMatchesChannels() {
    let xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <tv>
      <programme start="20261116180000 +0100" stop="20261116190000 +0100" channel="tf1.fr">
        <title>Journal</title>
        <desc>Le 20h</desc>
      </programme>
      <programme start="20261116190000 +0100" stop="20261116200000 +0100" channel="tf1.fr">
        <title>Film</title>
      </programme>
    </tv>
    """
    let entries = XMLTVParser.parse(string: xml)
    #expect(entries.count == 2)
    #expect(entries[0].title == "Journal")
    let channels = [
        IPTVChannel(id: "1", name: "TF1", epgChannelId: "tf1.fr"),
    ]
    let matched = XMLTVParser.match(entries: entries, to: channels)
    #expect(matched["1"]?.count == 2)
    #expect(matched["1"]?.first?.title == "Journal")
}
