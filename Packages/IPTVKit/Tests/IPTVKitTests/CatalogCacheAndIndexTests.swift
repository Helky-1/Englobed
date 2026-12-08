import Foundation
import Testing
@testable import IPTVKit

private func makeChannels(count: Int, prefix: String = "c") -> [IPTVChannel] {
    (0..<count).map { i in
        IPTVChannel(
            id: "\(prefix)\(i)",
            name: "Channel \(i)",
            categoryId: "cat\(i % 10)",
            streamId: "\(prefix)\(i)"
        )
    }
}

private func makeSnapshot(channelCount: Int, providerId: String = "") -> IPTVCatalogSnapshot {
    let channels = makeChannels(count: channelCount)
    let categories = (0..<10).map { IPTVCategory(id: "cat\($0)", name: "Cat \($0)") }
    return IPTVCatalogSnapshot(
        categories: categories,
        channels: channels,
        kind: .xtream,
        maxConnections: 1,
        providerId: providerId
    )
}

@Test func catalogDiskTTLFreshStaleAndFingerprint() throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-cat-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let cache = IPTVCatalogDiskCache(fingerprint: "fp-a", ttl: 60, directory: dir)
    let snap = makeSnapshot(channelCount: 5)
    cache.save(snap, fetchedAt: Date())
    #expect(cache.loadIfFresh()?.channels.count == 5)
    #expect(cache.isFresh())

    let staleCache = IPTVCatalogDiskCache(fingerprint: "fp-a", ttl: 0.001, directory: dir)
    staleCache.save(snap, fetchedAt: Date().addingTimeInterval(-10))
    #expect(staleCache.loadIfFresh() == nil)
    #expect(staleCache.loadStaleOrAny()?.channels.count == 5)

    let other = IPTVCatalogDiskCache(fingerprint: "fp-other", ttl: 60, directory: dir)
    #expect(other.loadIfFresh() == nil)
    #expect(other.loadStaleOrAny() == nil)
}

@Test func catalogDiskIgnoresUnreadableFile() throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-cat-bad-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let plist = dir.appendingPathComponent("fp-bad.catalog.plist")
    try Data("not-a-plist".utf8).write(to: plist)
    let meta = dir.appendingPathComponent("fp-bad.catalog.meta.json")
    try Data("{}".utf8).write(to: meta)
    let cache = IPTVCatalogDiskCache(fingerprint: "fp-bad", ttl: 60, directory: dir)
    #expect(cache.loadIfFresh() == nil)
    #expect(cache.loadStaleOrAny() == nil)
}

@Test func catalogDiskMigratesLegacyJSONWithoutCategoryIndex() throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-cat-legacy-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    let snap = makeSnapshot(channelCount: 3)
    // Ancien payload JSON avec channelIdsByCategory.
    struct Legacy: Encodable {
        var categories: [IPTVCategory]
        var channels: [IPTVChannel]
        var channelIdsByCategory: [String: [String]]
        var kind: IPTVSourceKind
        var maxConnections: Int
        var providerId: String
        var accountStatus: IPTVAccountStatus?
    }
    let legacy = Legacy(
        categories: snap.categories,
        channels: snap.channels,
        channelIdsByCategory: snap.channelIdsByCategory,
        kind: .xtream,
        maxConnections: 1,
        providerId: "",
        accountStatus: nil
    )
    try JSONEncoder().encode(legacy)
        .write(to: dir.appendingPathComponent("fp-legacy.catalog.json"))
    struct Meta: Encodable { var fetchedAt: Date; var channelCount: Int }
    try JSONEncoder().encode(Meta(fetchedAt: Date(), channelCount: 3))
        .write(to: dir.appendingPathComponent("fp-legacy.catalog.meta.json"))

    let cache = IPTVCatalogDiskCache(fingerprint: "fp-legacy", ttl: 3600, directory: dir)
    let loaded = try #require(cache.loadIfFresh())
    #expect(loaded.channels.count == 3)
    #expect(!loaded.channelIdsByCategory.isEmpty)
}

@Test func catalogLoadFreshDiskSkipsNetwork() async throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-swr-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let creds = IPTVCredentials(
        kind: .m3u,
        playlistURL: "http://127.0.0.1:9/missing-\(UUID().uuidString).m3u"
    )
    let fp = IPTVEPGDiskCache.fingerprint(for: creds)
    let cache = IPTVCatalogDiskCache(fingerprint: fp, ttl: 6 * 3600, directory: dir)
    let snap = makeSnapshot(channelCount: 8)
    cache.save(snap, fetchedAt: Date())

    let service = IPTVCatalogService(credentials: creds, catalogDiskCache: cache)
    let loaded = try await service.load(force: false)
    #expect(loaded.channels.count == 8)
    #expect(await service.hasPendingRevalidation == false)
}

@Test func catalogLoadFreshDiskEnsuresIndexedSQLite() async throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-indexed-swr-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let creds = IPTVCredentials(
        kind: .m3u,
        playlistURL: "http://127.0.0.1:9/missing-\(UUID().uuidString).m3u"
    )
    let fp = IPTVEPGDiskCache.fingerprint(for: creds)
    let cache = IPTVCatalogDiskCache(fingerprint: fp, ttl: 6 * 3600, directory: dir)
    let indexed = IPTVIndexedCatalogStore(fingerprint: fp, directory: dir)
    let snap = makeSnapshot(channelCount: 250)
    cache.save(snap, fetchedAt: Date())

    let service = IPTVCatalogService(
        credentials: creds,
        catalogDiskCache: cache,
        indexedCatalog: indexed
    )
    _ = try await service.load(force: false)

    #expect(try await service.indexedChannelCount() == 250)
    let page = try await service.indexedChannelIds(offset: 0, limit: 500)
    #expect(page.count == IPTVIndexedCatalogStore.maximumPageChannels)
    #expect(page.first == "c0")

    let catPage = try await service.indexedChannels(categoryId: "cat0", offset: 0, limit: 200)
    #expect(!catPage.isEmpty)
    #expect(catPage.allSatisfy { $0.categoryId == "cat0" })

    // Second load : fingerprint identique → pas de rewrite nécessaire (meta présente).
    _ = try await service.load(force: false)
    #expect(try await service.indexedChannelCount() == 250)
}

@Test func catalogForceClearAlsoClearsIndexed() async throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-indexed-clear-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let creds = IPTVCredentials(
        kind: .m3u,
        playlistURL: "http://127.0.0.1:9/missing-\(UUID().uuidString).m3u"
    )
    let fp = IPTVEPGDiskCache.fingerprint(for: creds)
    let cache = IPTVCatalogDiskCache(fingerprint: fp, ttl: 6 * 3600, directory: dir)
    let indexed = IPTVIndexedCatalogStore(fingerprint: fp, directory: dir)
    let snap = makeSnapshot(channelCount: 12)
    cache.save(snap, fetchedAt: Date())

    let service = IPTVCatalogService(
        credentials: creds,
        catalogDiskCache: cache,
        indexedCatalog: indexed
    )
    _ = try await service.load(force: false)
    #expect(try await service.indexedChannelCount() == 12)

    // force → clear plist + indexé ; réseau échoue → repli mémoire + resync SQLite.
    let afterForce = try await service.load(force: true)
    #expect(afterForce.channels.count == 12)
    #expect(cache.loadStaleOrAny() == nil)
    #expect(try await service.indexedChannelCount() == 12)
}

@Test func catalogLoadStaleServesDiskAndNetworkFailureFallsBack() async throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-swr-stale-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let creds = IPTVCredentials(
        kind: .m3u,
        playlistURL: "http://127.0.0.1:9/missing-\(UUID().uuidString).m3u"
    )
    let fp = IPTVEPGDiskCache.fingerprint(for: creds)
    let cache = IPTVCatalogDiskCache(fingerprint: fp, ttl: 1, directory: dir)
    let snap = makeSnapshot(channelCount: 4)
    cache.save(snap, fetchedAt: Date().addingTimeInterval(-120))

    let service = IPTVCatalogService(credentials: creds, catalogDiskCache: cache)
    let loaded = try await service.load(force: false)
    #expect(loaded.channels.count == 4)
    // SWR a planifié une revalidation (réseau échouera).
    if await service.hasPendingRevalidation {
        let updated = await service.awaitBackgroundRevalidation()
        #expect(updated == nil)
    }
}

@Test func catalogLoadNetworkFailureUsesDisk() async throws {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("IPTVKit-fail-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let creds = IPTVCredentials(
        kind: .m3u,
        playlistURL: "http://127.0.0.1:9/missing-\(UUID().uuidString).m3u"
    )
    let fp = IPTVEPGDiskCache.fingerprint(for: creds)
    // TTL 0 → jamais « frais », mais fichier présent pour failure-disk.
    let cache = IPTVCatalogDiskCache(fingerprint: fp, ttl: 0, directory: dir)
    let snap = makeSnapshot(channelCount: 6)
    cache.save(snap, fetchedAt: Date().addingTimeInterval(-10))

    let service = IPTVCatalogService(credentials: creds, catalogDiskCache: cache)
    // Mémoire vide + TTL 0 → path disk-stale puis revalidate, ou failure-disk.
    let loaded = try await service.load(force: false)
    #expect(loaded.channels.count == 6)
}

@Test func catalogIndexMatchesLegacyBuildOn20kChannels() {
    let snapshot = makeSnapshot(channelCount: 20_000)
    let index = IPTVIndex.build(snapshot: snapshot)

    // Ancienne logique store (apply manuel).
    var channelsById: [String: IPTVChannel] = [:]
    var orderedIds: [String] = []
    var channelsByCategoryId: [String: [String]] = [:]
    channelsById.reserveCapacity(snapshot.channels.count)
    orderedIds.reserveCapacity(snapshot.channels.count)
    for channel in snapshot.channels {
        channelsById[channel.id] = channel
        orderedIds.append(channel.id)
        if let cat = channel.categoryId {
            channelsByCategoryId[cat, default: []].append(channel.id)
        }
    }
    var orderedIndexById: [String: Int] = [:]
    for (i, id) in orderedIds.enumerated() {
        orderedIndexById[id] = i
    }

    #expect(index.channelsById.count == channelsById.count)
    #expect(index.orderedIds == orderedIds)
    #expect(index.orderedIndexById == orderedIndexById)
    #expect(index.channelsByCategoryId == channelsByCategoryId)
    #expect(index.categories == snapshot.categories)
    #expect(index.contentFingerprint.channelCount == 20_000)

    let again = IPTVIndex.build(snapshot: snapshot)
    #expect(again.contentFingerprint == index.contentFingerprint)
}

@Test func catalogContentFingerprintChangesWhenIdsChange() {
    let a = IPTVCatalogContentFingerprint.make(channelIds: (0..<100).map { "id\($0)" })
    let b = IPTVCatalogContentFingerprint.make(channelIds: (0..<100).map { "id\($0)" })
    let c = IPTVCatalogContentFingerprint.make(channelIds: (1..<101).map { "id\($0)" })
    #expect(a == b)
    #expect(a != c)
}

@Test func catalogDiskPreferredCodecRoundTrip() throws {
    let snap = makeSnapshot(channelCount: 50)
    for codec in [IPTVCatalogDiskCache.Codec.propertyListBinary, .json] {
        let data = try #require(IPTVCatalogDiskCache.encode(snap, codec: codec))
        let decoded = try #require(IPTVCatalogDiskCache.decodeSnapshot(from: data, codec: codec))
        #expect(decoded.channels.count == 50)
        #expect(decoded.channelIdsByCategory.count == 10)
    }
}
