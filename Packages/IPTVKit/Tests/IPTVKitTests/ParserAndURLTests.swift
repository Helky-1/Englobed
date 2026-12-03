import Foundation
import Testing
@testable import IPTVKit

@Test func logoURLResolvesRelativeAndEncoded() {
    let base = URL(string: "http://portal.example:8080")!
    let relative = IPTVLogoURL.resolve("/images/tf1.png", relativeTo: base)
    #expect(relative?.absoluteString == "http://portal.example:8080/images/tf1.png")
    let spaced = IPTVLogoURL.resolve("http://cdn.example/logo TF1.png")
    #expect(spaced?.absoluteString.contains("logo") == true)
    #expect(spaced?.scheme == "http")
    #expect(IPTVLogoURL.resolve("//cdn.example/a.png")?.absoluteString == "http://cdn.example/a.png")
    let httpsRelative = IPTVLogoURL.resolve("//cdn.example/a.png", relativeTo: URL(string: "https://x")!)
    #expect(httpsRelative?.scheme == "https")
    #expect(IPTVLogoURL.resolve("\"http://cdn.example/q.png\"")?.host == "cdn.example")
    #expect(IPTVLogoURL.resolve("cdn.example.com/logos/tf1.png")?.host == "cdn.example.com")
    #expect(IPTVLogoURL.resolve("") == nil)
    #expect(IPTVLogoURL.resolve("not a url") == nil)
}

@Test func xmltvIndexMapsSubsetWithoutFullRematch() {
    let now = Date()
    let entries = [
        IPTVEPGEntry(
            id: "a-1",
            channelId: "tf1.fr",
            title: "News",
            start: now,
            end: now.addingTimeInterval(3600)
        ),
        IPTVEPGEntry(
            id: "b-1",
            channelId: "m6.fr",
            title: "Show",
            start: now,
            end: now.addingTimeInterval(1800)
        ),
    ]
    let index = XMLTVParser.indexByXMLTVChannel(entries, limit: 4, now: now)
    #expect(index["tf1.fr"]?.count == 1)
    let channels = [
        IPTVChannel(id: "1", name: "TF1", epgChannelId: "tf1.fr", streamId: "1"),
    ]
    let mapped = XMLTVParser.mapIndex(index, to: channels)
    #expect(mapped["1"]?.first?.title == "News")
    #expect(mapped["1"]?.first?.channelId == "1")
}

@Test func boundedEPGRetainsOtherCategories() {
    let now = Date()
    func entry(_ id: String, channel: String) -> IPTVEPGEntry {
        IPTVEPGEntry(
            id: id,
            channelId: channel,
            title: id,
            start: now,
            end: now.addingTimeInterval(3600)
        )
    }
    let map = [
        "a": [entry("1", channel: "a")],
        "b": [entry("2", channel: "b")],
        "c": [entry("3", channel: "c")],
    ]
    let kept = IPTVCatalogService.boundedEPG(map, prefer: ["b"], limit: 4, retainOthers: true)
    #expect(kept["b"] != nil)
    #expect(kept["a"] != nil)
    #expect(kept["c"] != nil)
    let strict = IPTVCatalogService.boundedEPG(map, prefer: ["b"], limit: 4, retainOthers: false)
    #expect(strict.keys.sorted() == ["b"])
}

@Test func m3uParserReadsExtinfAndGroups() {
    let text = """
    #EXTM3U
    #EXTINF:-1 tvg-id="tf1.fr" tvg-logo="http://logo/tf1.png" group-title="FR",TF1
    http://cdn.example/tf1.m3u8
    #EXTINF:-1 tvg-logo="http://logo/space logo.png" group-title="FR",France 2
    http://cdn.example/f2.ts
    #EXTINF:-1 group-title="Sport",beIN
    http://cdn.example/bein.m3u8
    """
    let channels = M3UParser.parse(text)
    #expect(channels.count == 3)
    #expect(channels[0].id == "tf1.fr")
    #expect(channels[0].name == "TF1")
    #expect(channels[0].logoURL?.absoluteString == "http://logo/tf1.png")
    #expect(channels[1].logoURL != nil)
    #expect(channels[0].groupTitle == "FR")
    // Sans tvg-id : id stable hashé (pas m3u-<index>).
    #expect(channels[1].id.hasPrefix("m3u-"))
    #expect(channels[1].id != "m3u-2")
    #expect(channels[1].id == M3UParser.parse(text)[1].id)
    #expect(channels[2].id.hasPrefix("m3u-"))
    #expect(channels[2].id != "m3u-3")
    #expect(channels[1].id != channels[2].id)
    let groups = M3UParser.groups(from: channels)
    #expect(groups.map(\.name) == ["FR", "Sport"])
}

@Test func m3uParserDedupesTvgIds() {
    let text = """
    #EXTM3U
    #EXTINF:-1 tvg-id="same.fr",A
    http://cdn.example/a.m3u8
    #EXTINF:-1 tvg-id="same.fr",B
    http://cdn.example/b.m3u8
    """
    let channels = M3UParser.parse(text)
    #expect(channels.map(\.id) == ["same.fr", "same.fr#2"])
    #expect(channels.map(\.epgChannelId) == ["same.fr", "same.fr"])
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
        IPTVChannel(id: "1", name: "TF1", epgChannelId: "tf1.fr", providerId: "", streamId: "1"),
    ]
    let matched = XMLTVParser.match(entries: entries, to: channels)
    #expect(matched["1"]?.count == 2)
    #expect(matched["1"]?.first?.title == "Journal")
}

@Test func xtreamStableIdsDedupeKeepApiStreamId() {
    // Simulation de la même règle que XtreamClient.liveStreams (base + #n).
    var used = Set<String>()
    func unique(_ base: String) -> String {
        var id = base
        var n = 2
        while used.contains(id) {
            id = "\(base)#\(n)"
            n += 1
        }
        used.insert(id)
        return id
    }
    let a = unique("10")
    let b = unique("10")
    #expect(a == "10")
    #expect(b == "10#2")
    let channel = IPTVChannel(id: b, name: "Dup", streamId: "10")
    #expect(channel.apiStreamId == "10")
    let named = channel.namespaced(forProvider: "p")
    #expect(named.id == "p:10#2")
    #expect(named.streamId == "10")
    #expect(named.apiStreamId == "10")
}

@Test func channelNamespaceKeepsApiStreamId() {
    let local = IPTVChannel(
        id: "42",
        name: "TF1",
        categoryId: "news",
        epgChannelId: "tf1.fr"
    )
    let global = local.namespaced(forProvider: "prov-a")
    #expect(global.id == "prov-a:42")
    #expect(global.streamId == "42")
    #expect(global.apiStreamId == "42")
    #expect(global.providerId == "prov-a")
    #expect(global.categoryId == "prov-a:news")
}

@Test func snapshotNamespaceBuildsCategoryIndex() {
    let snap = IPTVCatalogSnapshot(
        categories: [IPTVCategory(id: "news", name: "News")],
        channels: [
            IPTVChannel(id: "1", name: "A", categoryId: "news"),
            IPTVChannel(id: "2", name: "B", categoryId: "news"),
        ],
        kind: .xtream,
        maxConnections: 2
    )
    let named = snap.namespaced(forProvider: "p1", displayName: "Alpha", annotateCategories: true)
    #expect(named.providerId == "p1")
    #expect(named.maxConnections == 2)
    #expect(named.categories.first?.id == "p1:news")
    #expect(named.categories.first?.name == "News — Alpha")
    #expect(named.channelIdsByCategory["p1:news"]?.count == 2)
    #expect(named.channels.map(\.id) == ["p1:1", "p1:2"])
    #expect(named.channels.map(\.streamId) == ["1", "2"])
}

@Test func providerModelRoundTrip() throws {
    let provider = IPTVProvider(
        id: "abc",
        name: "Portal",
        credentials: IPTVCredentials(kind: .m3u, playlistURL: "http://x/list.m3u"),
        isEnabled: true,
        sortOrder: 1
    )
    let data = try JSONEncoder().encode(provider)
    let decoded = try JSONDecoder().decode(IPTVProvider.self, from: data)
    #expect(decoded.id == "abc")
    #expect(decoded.name == "Portal")
    #expect(decoded.credentials.kind == .m3u)
    #expect(decoded.isReady)
}

@Test func accountStatusParsesXtreamUserInfo() {
    let status = IPTVAccountStatus.fromXtreamUserInfo(
        maxConnectionsRaw: "3",
        activeConnectionsRaw: "1",
        status: "Active",
        expDateRaw: "1893456000"
    )
    #expect(status.maxConnections == 3)
    #expect(status.activeConnections == 1)
    #expect(status.status == "Active")
    #expect(status.expiresAt == Date(timeIntervalSince1970: 1_893_456_000))

    let unlimited = IPTVAccountStatus.fromXtreamUserInfo(
        maxConnectionsRaw: nil,
        activeConnectionsRaw: nil,
        status: "  ",
        expDateRaw: "0"
    )
    #expect(unlimited.maxConnections == 1)
    #expect(unlimited.activeConnections == nil)
    #expect(unlimited.status == nil)
    #expect(unlimited.expiresAt == nil)
}

@Test func snapshotKeepsAccountStatusWhenNamespaced() {
    let account = IPTVAccountStatus(maxConnections: 4, status: "Active")
    let snap = IPTVCatalogSnapshot(
        categories: [],
        channels: [IPTVChannel(id: "1", name: "A")],
        kind: .xtream,
        maxConnections: 4,
        accountStatus: account
    )
    let named = snap.namespaced(forProvider: "p1", displayName: "Alpha")
    #expect(named.accountStatus == account)
    #expect(named.maxConnections == 4)
}
