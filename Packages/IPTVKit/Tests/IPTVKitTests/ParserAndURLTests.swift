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
    let hls = try await client.livePlaybackURL(streamId: "7", format: .hls)
    #expect(hls.query == nil)
    #expect(hls.absoluteString.contains("a%2Fb"))
    #expect(hls.absoluteString.contains("p%40ss") || hls.absoluteString.contains("p@ss"))
    #expect(hls.lastPathComponent == "7.m3u8")
    let ts = try await client.livePlaybackURL(streamId: "7", format: .ts)
    #expect(ts.query == nil)
    #expect(ts.absoluteString.contains("a%2Fb"))
    #expect(ts.absoluteString.contains("p%40ss") || ts.absoluteString.contains("p@ss"))
    #expect(ts.lastPathComponent == "7.ts")
    let auto = try await client.livePlaybackURL(streamId: "7", format: .auto)
    #expect(auto.lastPathComponent == "7.ts")
    #expect(auto.absoluteString == ts.absoluteString)
}

@Test func streamFormatMemoryRoundTrip() {
    let suite = "IPTVKit-format-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    #expect(IPTVStreamFormatStore.preference(in: defaults) == .auto)
    IPTVStreamFormatStore.setPreference(.hls, in: defaults)
    #expect(IPTVStreamFormatStore.preference(in: defaults) == .hls)
    #expect(IPTVStreamFormatStore.remembered(providerId: "prov", in: defaults) == nil)
    IPTVStreamFormatStore.remember(.ts, providerId: "prov", in: defaults)
    #expect(IPTVStreamFormatStore.remembered(providerId: "prov", in: defaults) == .ts)
    #expect(defaults.string(forKey: IPTVStreamFormatStore.providerKey("prov")) == "ts")
    #expect(defaults.string(forKey: IPTVStreamFormatStore.globalKey) == "hls")
    IPTVStreamFormatStore.remember(.auto, providerId: "prov", in: defaults)
    #expect(IPTVStreamFormatStore.remembered(providerId: "prov", in: defaults) == .ts)
    #expect(XtreamClient.shortEPGTimeout == 8)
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

@Test func namespacedIDBridgesLocalAndGlobal() {
    #expect(IPTVNamespacedID.local("p1:42", providerId: "p1") == "42")
    #expect(IPTVNamespacedID.local("42", providerId: "p1") == "42")
    #expect(IPTVNamespacedID.global("42", providerId: "p1") == "p1:42")
    #expect(IPTVNamespacedID.global("p1:42", providerId: "p1") == "p1:42")
    #expect(IPTVNamespacedID.localCategory("p1:news", providerId: "p1") == "news")
    #expect(IPTVNamespacedID.localCategory(IPTVCatalogService.allCategoryId, providerId: "p1") == nil)
    #expect(IPTVNamespacedID.localCategory(nil, providerId: "p1") == nil)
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

@Test func xmltvDateParsesOffsetsAndRejectsInvalid() throws {
    let utc = try gregorianUTC(2026, 11, 16, 18, 0, 0)
    #expect(XMLTVDate.parse("20261116180000 Z") == utc)
    #expect(XMLTVDate.parse("20261116180000z") == utc)
    #expect(XMLTVDate.parse("20261116180000") == utc)
    #expect(XMLTVDate.parse("202611161800") == utc)
    #expect(XMLTVDate.parse("2026-11-16 18:00:00") == utc)
    #expect(XMLTVDate.parse("2026-11-16T18:00:00") == utc)
    #expect(XMLTVDate.parse("20261116T180000Z") == utc)

    let plusOne = try gregorianUTC(2026, 11, 16, 17, 0, 0)
    #expect(XMLTVDate.parse("20261116180000 +0100") == plusOne)
    #expect(XMLTVDate.parse("20261116180000+01:00") == plusOne)
    #expect(XMLTVDate.parse("202611161800 +0100") == plusOne)

    let minusFive = try gregorianUTC(2026, 11, 16, 23, 0, 0)
    #expect(XMLTVDate.parse("20261116180000 -0500") == minusFive)

    #expect(XMLTVDate.parse("20261316180000") == nil)
    #expect(XMLTVDate.parse("20261116") == nil)
    #expect(XMLTVDate.parse("20260230120000") == nil)
    #expect(XMLTVDate.parse("abcdefghijklmn") == nil)
    #expect(XMLTVDate.parse("2026AB16180000") == nil)
    #expect(XMLTVDate.parse("") == nil)
    #expect(XMLTVDate.parse(nil) == nil)
}

@Test func xmltvLegacyParseKeepsProgrammesOutsideTheWindow() {
    let xml = """
    <tv>
      <programme start="20200101120000" stop="20200101130000" channel="old.fr">
        <title>Archive</title>
        <desc>\(String(repeating: "x", count: 400))</desc>
      </programme>
    </tv>
    """
    let entries = XMLTVParser.parse(string: xml)
    #expect(entries.count == 1)
    #expect(entries.first?.title == "Archive")
    #expect(entries.first?.summary?.count == 280)
}

@Test func xmltvStreamFiltersWindowChannelsAndCap() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let liveStart = now.addingTimeInterval(-1_800)
    let liveEnd = now.addingTimeInterval(1_800)
    let soonStart = now.addingTimeInterval(3_600)
    let soonEnd = now.addingTimeInterval(7_200)
    let laterStart = now.addingTimeInterval(10_800)
    let laterEnd = now.addingTimeInterval(14_400)
    let farStart = now.addingTimeInterval(48 * 3_600)
    let farEnd = farStart.addingTimeInterval(3_600)
    let pastStart = now.addingTimeInterval(-7_200)
    let xml = """
    <tv>
      <programme start="\(xmltvStamp(pastStart))" stop="\(xmltvStamp(now))" channel="a.fr">
        <title>Past</title>
      </programme>
      <programme start="\(xmltvStamp(laterStart))" stop="\(xmltvStamp(laterEnd))" channel="TF1.fr">
        <title>Later</title>
      </programme>
      <programme start="\(xmltvStamp(soonStart))" stop="\(xmltvStamp(soonEnd))" channel="tf1.fr">
        <title>Soon</title>
      </programme>
      <programme start="\(xmltvStamp(liveStart))" stop="\(xmltvStamp(liveEnd))" channel="TF1.fr">
        <title>Live</title>
      </programme>
      <programme start="\(xmltvStamp(farStart))" stop="\(xmltvStamp(farEnd))" channel="tf1.fr">
        <title>Far</title>
      </programme>
      <programme start="\(xmltvStamp(liveStart))" stop="\(xmltvStamp(liveEnd))" channel="m6.fr">
        <title>Other</title>
      </programme>
    </tv>
    """
    let url = try writeXML(xml)
    defer { try? FileManager.default.removeItem(at: url) }
    let options = XMLTVParseOptions(
        wantedChannelIds: ["tf1.fr"],
        now: now,
        pastTolerance: 0,
        horizon: 36 * 3_600,
        maxProgrammesPerChannel: 2
    )
    let index = XMLTVParser.parse(contentsOf: url, options: options)
    #expect(index.keys.sorted() == ["tf1.fr"])
    let titles = index["tf1.fr"]?.map(\.title)
    #expect(titles == ["Live", "Soon"])
    #expect(index["tf1.fr"]?.first?.start == liveStart)
}

@Test func xmltvTruncatedFileKeepsProgrammesAlreadyRead() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let start = xmltvStamp(now)
    let end = xmltvStamp(now.addingTimeInterval(3_600))
    let xml = """
    <?xml version="1.0"?>
    <tv>
      <programme start="\(start)" stop="\(end)" channel="a.fr"><title>Keep</title></programme>
      <programme start="\(start)" stop="\(end)" channel="a.fr"><title>Cut
    """
    let url = try writeXML(xml)
    defer { try? FileManager.default.removeItem(at: url) }
    let options = XMLTVParseOptions(wantedChannelIds: ["a.fr"], now: now, horizon: 36 * 3_600)
    let index = XMLTVParser.parse(contentsOf: url, options: options)
    #expect(index["a.fr"]?.map(\.title) == ["Keep"])

    let garbage = try writeXML("this is not xml <<")
    defer { try? FileManager.default.removeItem(at: garbage) }
    #expect(XMLTVParser.parse(contentsOf: garbage, options: options).isEmpty)
}

private func gregorianUTC(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int) throws -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))
    return try #require(date)
}

private func xmltvStamp(_ date: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    return String(
        format: "%04d%02d%02d%02d%02d%02d Z",
        parts.year ?? 0,
        parts.month ?? 0,
        parts.day ?? 0,
        parts.hour ?? 0,
        parts.minute ?? 0,
        parts.second ?? 0
    )
}

private func writeXML(_ xml: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("xmltv-\(UUID().uuidString).xml")
    try Data(xml.utf8).write(to: url)
    return url
}
