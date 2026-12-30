import Foundation
import Testing
@testable import StremioKit


private func fixture(_ name: String) throws -> Data {
    let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
        ?? Bundle.module.url(forResource: name, withExtension: "json")
    guard let url else { throw StremioAPIError(message: "fixture manquante: \(name)") }
    return try Data(contentsOf: url)
}

@Test func envelopeDecodesResult() throws {
    let data = try fixture("envelope_result")
    let created = try StremioEnvelope.decode(LinkCreateResult.self, from: data)
    #expect(created.code == "ABCD")
    #expect(created.isValid)
}

@Test func envelopeDecodesErrorFirst() throws {
    let data = try fixture("envelope_error")
    do {
        _ = try StremioEnvelope.decode(LinkCreateResult.self, from: data)
        Issue.record("devrait lever")
    } catch let error as StremioAPIError {
        #expect(error.code == 1)
        #expect(error.isInvalidCredentials)
    }
}

@Test func pendingLinkCode101() {
    #expect(StremioAPIError(code: 101).isPendingLink)
}

@Test func manifestParsesStringAndObjectResources() throws {
    let manifest = try JSONDecoder().decode(AddonManifest.self, from: try fixture("manifest_mixed_resources"))
    #expect(manifest.resources?.count == 4)
    #expect(manifest.supports(resource: "catalog", type: "movie", id: "tt1"))
    #expect(manifest.supports(resource: "stream", type: "movie", id: "tt1"))
    #expect(!manifest.supports(resource: "stream", type: "series", id: "tt1"))
    #expect(manifest.supports(resource: "meta", type: "series", id: "tt1"))
    #expect(manifest.supports(resource: "subtitles", type: "movie", id: "tt9"))

    let home = (manifest.catalogs ?? []).filter(\.isHomeEligible)
    #expect(home.map(\.id) == ["top", "live"])
    #expect(manifest.catalogs?.first(where: { $0.id == "search" })?.supportsSearch == true)
    let discover = (manifest.catalogs ?? []).filter(\.isDiscoverEligible)
    #expect(discover.map(\.id).sorted() == ["live", "top"])
    #expect(manifest.catalogs?.first(where: { $0.id == "search" })?.isDiscoverEligible == false)
}

@Test func discoverFiltersIgnoreSearchAndSkip() {
    let catalog = AddonCatalog(
        type: "movie",
        id: "top",
        name: "Top",
        extra: [
            AddonExtra(name: "genre", options: ["Action", "Comedy"]),
            AddonExtra(name: "search"),
            AddonExtra(name: "skip"),
            AddonExtra(name: "year", isRequired: true, options: ["2024", "2023"]),
        ]
    )
    #expect(catalog.discoverFilters.map(\.name) == ["genre", "year"])
    #expect(catalog.isDiscoverEligible)
}

@Test func catalogAndMetaDecode() throws {
    let catalog = try JSONDecoder().decode(CatalogResponse.self, from: try fixture("catalog"))
    #expect(catalog.metas.count == 2)
    let meta = try JSONDecoder().decode(MetaResponse.self, from: try fixture("meta_series")).meta
    #expect(meta.sortedVideos.map(\.id) == ["tt111:1:1", "tt111:1:2", "tt111:2:1", "tt111:2:2"])
    #expect(meta.sortedVideos[3].title == "CinemetaName")
    #expect(meta.sortedVideos[3].episode == 2)
    #expect(meta.sortedVideos[3].overview == "Via name/number")
    #expect(meta.imdbID == "tt111")
    #expect(meta.moviedbID == "42")
    #expect(meta.libraryLookupIDs.contains("tmdb:42"))
    #expect(StremioMeta.seriesID(fromEpisodeID: "tt111:1:2") == "tt111")
    #expect(StremioMeta.seriesID(fromEpisodeID: "kitsu:123:2:5") == "kitsu:123")
}

@Test func streamsDecodeProxyHeadersAndLabels() throws {
    let streams = try JSONDecoder().decode(StreamsResponse.self, from: try fixture("streams")).streams
    #expect(streams.count == 5)
    #expect(streams[0].displayLabel == "Show.S01E01.1080p.mkv")
    #expect(streams[0].requestHeaders["User-Agent"] == "Stremio")
    #expect(streams[0].isHTTPPlayable)
    #expect(streams[1].isTorrentOnly)
    #expect(streams[2].requestHeaders["User-Agent"] == "Flat")
    #expect(!streams[3].isHTTPPlayable)
    #expect(streams[4].externalUrl != nil)

    let options = streams.enumerated().map {
        StreamOption(addonID: "a", addonName: "A", stream: $0.element)
    }
    let dup = options + [StreamOption(addonID: "a", addonName: "A", stream: streams[0])]
    #expect(StreamList.deduplicated(dup).count == options.count)
}

/// Nuvio Live Sports : aucun flux exclu — Direct HLS + externalUrl (donate, /watch?url=).
@Test func nuvioSportsStreamsKeepDirectHTTP() throws {
    let streams = try JSONDecoder().decode(StreamsResponse.self, from: try fixture("nuvio-sports-streams")).streams
    #expect(streams.count >= 2)
    let resolved = streams.map { $0.resolvingPlayback(baseURL: "https://nuviosports.xyz") }
    #expect(resolved.count == streams.count)
    #expect(resolved.filter(\.isHTTPPlayable).count == streams.count)
    #expect(resolved.contains { $0.playbackURL?.contains("manifest.m3u8") == true })

    let donate = StremioStream(name: "Support", externalUrl: "https://nuviosports.xyz/donate")
        .resolvingPlayback(baseURL: "https://nuviosports.xyz")
    #expect(donate.isHTTPPlayable)
    #expect(donate.playbackURL == "https://nuviosports.xyz/donate")

    let wrapped = StremioStream(
        name: "Web",
        externalUrl: "/watch?url=" + "https://cdn.example/live.m3u8".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
    )
    let unwrapped = wrapped.resolvingPlayback(baseURL: "https://nuviosports.xyz")
    #expect(unwrapped.isHTTPPlayable)
    #expect(unwrapped.playbackURL == "https://cdn.example/live.m3u8")
}

@Test func nuvioSportsManifestSupportsTVStreamIds() throws {
    let manifest = try JSONDecoder().decode(AddonManifest.self, from: try fixture("nuvio-sports-manifest"))
    #expect(manifest.supports(resource: "stream", type: "tv", id: "nuvio_sport_ts_match"))
    #expect(!manifest.supports(resource: "stream", type: "movie", id: "nuvio_sport_ts_match"))
    #expect(!manifest.supports(resource: "stream", type: "tv", id: "tt1234567"))
}

@Test func subtitlesKeepOnlyHTTP() throws {
    let subs = try JSONDecoder().decode(SubtitlesResponse.self, from: try fixture("subtitles")).subtitles
    let http = subs.filter(\.isHTTP)
    #expect(http.count == 2)
}

@Test func libraryItemAndMerge() throws {
    let item = try JSONDecoder().decode(LibraryItem.self, from: try fixture("library_item"))
    #expect(item.state.timeOffset == 120_000)
    #expect(abs(item.state.positionSeconds - 120) < 0.01)
    #expect(!item.state.isWatched)

    let older = LibraryItem(
        _id: item._id, name: item.name, type: item.type, _mtime: FlexibleDate(Date(timeIntervalSince1970: 1)),
        state: item.state
    )
    let newer = LibraryItem(
        _id: item._id, name: item.name, type: item.type, _mtime: FlexibleDate(Date(timeIntervalSince1970: 100)),
        state: item.state
    )
    #expect(LibraryMerge.resolve(local: older, remote: newer) == .takeRemote(newer))
    #expect(LibraryMerge.resolve(local: newer, remote: older) == .pushLocal)
    #expect(LibraryMerge.resolve(local: newer, remote: newer) == .keepLocal)

    let key = LibraryItem.localKey(type: "series", stremioID: "tt111:extra")
    #expect(LibraryItem.parseLocalKey(key)?.stremioID == "tt111:extra")
}

@Test func watchedBitfieldRoundTrip() throws {
    let ids = ["tt111:1:1", "tt111:1:2", "tt111:1:3", "tt111:1:4", "tt111:1:5"]
    let flags = [true, false, true, true, false]
    // Ancre Stremio = dernier épisode vu (index 3), longueur = index + 1.
    let encoded = WatchedBitfield.encode(watchedFlags: flags, episodeIDs: ids)
    let parsed = try #require(WatchedBitfield.parse(encoded))
    #expect(parsed.anchorVideoID == "tt111:1:4")
    #expect(parsed.anchorLength == 4)

    let aligned = WatchedBitfield.realign(parsed: parsed, episodeIDs: ids)
    #expect(aligned == flags)

    let missing = WatchedBitfield.realign(parsed: parsed, episodeIDs: ["other:1:1"])
    #expect(missing.allSatisfy { !$0 })

    let marked = try #require(
        WatchedBitfield.marking(videoID: "tt111:1:5", watched: true, raw: encoded, episodeIDs: ids)
    )
    let markedFlags = WatchedBitfield.realign(parsed: WatchedBitfield.parse(marked), episodeIDs: ids)
    #expect(markedFlags == [true, false, true, true, true])

    // Anchor id with colons in the series part.
    let fancy = WatchedBitfield.encode(watchedFlags: [true], episodeIDs: ["kitsu:42:1:1"])
    #expect(WatchedBitfield.parse(fancy)?.anchorVideoID == "kitsu:42:1:1")

    // Exemple officiel stremio-core : 5 premiers épisodes vus.
    let core = "tt2934286:1:5:5:eJyTZwAAAEAAIA=="
    let coreParsed = try #require(WatchedBitfield.parse(core))
    #expect(coreParsed.anchorVideoID == "tt2934286:1:5")
    #expect(coreParsed.anchorLength == 5)
    let coreIDs = (1...9).map { "tt2934286:1:\($0)" }
    let coreFlags = WatchedBitfield.realign(parsed: coreParsed, episodeIDs: coreIDs)
    #expect(coreFlags.prefix(5).allSatisfy { $0 })
    #expect(coreFlags.dropFirst(5).allSatisfy { !$0 })

    // Ancre exacte absente mais même S/E (addon meta avec préfixe différent).
    let altIDs = (1...5).map { "tmdb:42:1:\($0)" }
    let altFlags = WatchedBitfield.realign(parsed: coreParsed, episodeIDs: altIDs)
    #expect(altFlags == [true, true, true, true, true])

    // Écriture « marquer vu » avec id TMDB alors que la bitfield / liste est en IMDb.
    let crossMark = try #require(
        WatchedBitfield.marking(
            videoID: "tmdb:42:1:3",
            watched: true,
            raw: nil,
            episodeIDs: ids
        )
    )
    let crossFlags = WatchedBitfield.realign(parsed: WatchedBitfield.parse(crossMark), episodeIDs: ids)
    #expect(crossFlags == [false, false, true, false, false])
}

@Test func libraryMergeAbsorbsRemoteWatched() {
    let remoteIds = (1...5).map { "tt1:1:\($0)" }
    let remoteFlags = [true, true, true, true, true]
    let remoteWatched = WatchedBitfield.encode(watchedFlags: remoteFlags, episodeIDs: remoteIds)
    let emptyLocal = WatchedBitfield.encode(
        watchedFlags: [false, false, false, false, false],
        episodeIDs: remoteIds
    )

    let remote = LibraryItem(
        _id: "tt1", name: "Show", type: "series",
        _mtime: FlexibleDate(Date(timeIntervalSince1970: 1)),
        state: LibraryState(watched: remoteWatched)
    )
    let localNil = LibraryItem(
        _id: "tt1", name: "Show", type: "series",
        _mtime: FlexibleDate(Date(timeIntervalSince1970: 100)),
        state: LibraryState(watched: nil)
    )
    #expect(LibraryMerge.resolve(local: localNil, remote: remote) == .pushLocal)
    #expect(LibraryMerge.absorbRemoteWatched(local: localNil, remote: remote).state.watched == remoteWatched)

    // Local parseable mais 0 coche (ou plus pauvre) ne doit plus bloquer la S1 cloud.
    let localEmpty = LibraryItem(
        _id: "tt1", name: "Show", type: "series",
        _mtime: FlexibleDate(Date(timeIntervalSince1970: 100)),
        state: LibraryState(watched: emptyLocal)
    )
    let healedEmpty = LibraryMerge.absorbRemoteWatched(local: localEmpty, remote: remote)
    #expect(healedEmpty.state.watched == remoteWatched)
    #expect(WatchedBitfield.watchedCount(healedEmpty.state.watched) == 5)

    let localPartial = LibraryItem(
        _id: "tt1", name: "Show", type: "series",
        _mtime: FlexibleDate(Date(timeIntervalSince1970: 100)),
        state: LibraryState(watched: WatchedBitfield.encode(
            watchedFlags: [true, false, false, false, false],
            episodeIDs: remoteIds
        ))
    )
    let healedPartial = LibraryMerge.absorbRemoteWatched(local: localPartial, remote: remote)
    #expect(WatchedBitfield.watchedCount(healedPartial.state.watched) == 5)
}

@Test func pathEncodingKeepsColonsAndExtras() {
    #expect(StremioPathEncoding.pathSegment("tt123:1:2") == "tt123:1:2")
    #expect(StremioPathEncoding.normalizeTransportURL("https://x/addon/manifest.json/") == "https://x/addon")
    #expect(
        StremioPathEncoding.normalizeTransportURL(
            "https://nuviosports.xyz/eyJhIjoiY29uZmlnIn0/manifest.json?f=all"
        ) == "https://nuviosports.xyz/eyJhIjoiY29uZmlnIn0"
    )
    #expect(
        StremioPathEncoding.normalizeTransportURL(
            "https://x/addon/manifest.json#section"
        ) == "https://x/addon"
    )
    let extras = StremioPathEncoding.extrasSegment(search: "matrix reloaded", skip: 10)
    #expect(extras?.contains("search=") == true)
    #expect(extras?.contains("&skip=10") == true)
    #expect(extras?.contains(" ") == false)

    let url = AddonURLBuilder.stream(base: "https://addon.example", type: "series", id: "tt1:1:2")
    #expect(url?.absoluteString == "https://addon.example/stream/series/tt1:1:2.json")
    let page = AddonURLBuilder.catalog(base: "https://addon.example", type: "movie", catalogID: "top", skip: 40)
    #expect(page?.absoluteString == "https://addon.example/catalog/movie/top/skip=40.json")
    let filtered = AddonURLBuilder.catalog(
        base: "https://addon.example",
        type: "movie",
        catalogID: "top",
        skip: 20,
        extras: ["genre": "Action", "year": "2024"]
    )
    #expect(filtered?.absoluteString == "https://addon.example/catalog/movie/top/genre=Action&skip=20&year=2024.json")

    let nuvioBase = "https://nuviosports.xyz/eyJhIjoiY29uZmlnIn0/manifest.json?f=all"
    let live = AddonURLBuilder.catalog(
        base: nuvioBase,
        type: "tv",
        catalogID: "nuvio_sports_live"
    )
    #expect(
        live?.absoluteString
            == "https://nuviosports.xyz/eyJhIjoiY29uZmlnIn0/catalog/tv/nuvio_sports_live.json"
    )
    #expect(AddonURLBuilder.manifest(base: nuvioBase)?.absoluteString
        == "https://nuviosports.xyz/eyJhIjoiY29uZmlnIn0/manifest.json")
}

@Test func flexibleDateAcceptsEpochAndISO() throws {
    struct Box: Decodable { var d: FlexibleDate }
    let ms = try JSONDecoder().decode(Box.self, from: Data("{\"d\":1718476200123}".utf8))
    #expect(abs(ms.d.date.timeIntervalSince1970 - 1_718_476_200.123) < 0.01)
    let iso = try JSONDecoder().decode(Box.self, from: Data("{\"d\":\"2024-06-15T18:30:00Z\"}".utf8))
    #expect(Calendar.current.component(.year, from: iso.d.date) == 2024)
}

@Test func hydrateCachedAddonsFromDiskWithoutNetwork() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("englobed-hydrate-\(UUID().uuidString)", isDirectory: true)
    let manifests = root.appendingPathComponent("manifests", isDirectory: true)
    try FileManager.default.createDirectory(at: manifests, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }

    let base = "https://addon.example"
    let transport = "https://addon.example/manifest.json"
    let collection: [[String: String]] = [["transport": transport, "base": base]]
    let collectionData = try JSONSerialization.data(withJSONObject: collection)
    try collectionData.write(to: root.appendingPathComponent("addon-collection.json"), options: .atomic)

    let manifestData = try fixture("manifest_mixed_resources")
    let fileName = Data(base.utf8).base64EncodedString()
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "+", with: "-") + ".json"
    try manifestData.write(to: manifests.appendingPathComponent(fileName), options: .atomic)

    let empty = LiveAddonRepository(cacheDirectory: root.appendingPathComponent("missing"))
    #expect(empty.hydrateCachedAddons().isEmpty)

    let repo = LiveAddonRepository(cacheDirectory: root)
    let hydrated = repo.hydrateCachedAddons()
    #expect(hydrated.count == 1)
    #expect(hydrated[0].manifest.id == "com.example.addon")
    #expect(hydrated[0].baseURL == base)
    #expect(repo.cachedAddons().count == 1)
}

@Test func dedupeAddonCollectionBases() {
    let entries = [
        AddonCollectionEntry(transportUrl: "https://a.example/manifest.json"),
        AddonCollectionEntry(transportUrl: "https://a.example/manifest.json/"),
        AddonCollectionEntry(
            transportUrl: "https://b.example/manifest.json",
            flags: AddonDescriptorFlags(official: true, protected: true)
        ),
    ]
    let bases = LiveAddonRepository.dedupeBases(entries)
    #expect(bases.count == 2)
    #expect(bases.map(\.base).contains("https://a.example"))
    #expect(bases.map(\.base).contains("https://b.example"))
    #expect(bases.first(where: { $0.base == "https://b.example" })?.flags.protected == true)
}

@Test func remainingAddonsAfterRemovingFiltersAndBlocksProtected() throws {
    let keep = InstalledAddon(
        transportURL: "https://keep.example/manifest.json",
        baseURL: "https://keep.example",
        manifest: AddonManifest(id: "com.keep", name: "Keep", version: "1.0.0")
    )
    let drop = InstalledAddon(
        transportURL: "https://drop.example/manifest.json",
        baseURL: "https://drop.example",
        manifest: AddonManifest(id: "com.drop", name: "Drop", version: "1.0.0")
    )
    let protected = InstalledAddon(
        transportURL: "https://protected.example/manifest.json",
        baseURL: "https://protected.example",
        manifest: AddonManifest(id: "com.protected", name: "Protected", version: "1.0.0"),
        flags: AddonDescriptorFlags(official: true, protected: true)
    )

    let remaining = try LiveAddonRepository.remainingAddons(
        afterRemoving: drop.id,
        from: [keep, drop, protected]
    )
    #expect(remaining.map(\.id) == [keep.id, protected.id])

    #expect(throws: StremioAPIError.self) {
        try LiveAddonRepository.remainingAddons(afterRemoving: protected.id, from: [keep, protected])
    }
    #expect(throws: StremioAPIError.self) {
        try LiveAddonRepository.remainingAddons(afterRemoving: "missing", from: [keep])
    }
}

@Test func addonCollectionEntryDecodesFlags() throws {
    let json = Data("""
    {"transportUrl":"https://a.example/manifest.json","flags":{"official":true,"protected":true}}
    """.utf8)
    let entry = try JSONDecoder().decode(AddonCollectionEntry.self, from: json)
    #expect(entry.flags.official)
    #expect(entry.flags.protected)
    #expect(entry.baseURL == "https://a.example")
}
