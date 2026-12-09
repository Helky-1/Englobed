import Foundation
import Testing
@testable import IPTVKit

@Suite("IPTVIndexedCatalogStore")
struct IPTVIndexedCatalogStoreTests {
    @Test("Replace + page ids / channels bornée à 200")
    func replaceAndPage() async throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let snapshot = makeSnapshot(channelCount: 500, categories: 5)
        let store = IPTVIndexedCatalogStore(fingerprint: "test-page", directory: dir)
        try await store.replace(snapshot)

        let meta = try #require(await store.meta())
        #expect(meta.channelCount == 500)
        #expect(meta.kind == .m3u)
        #expect(try await store.isFresh(ttl: 3600))

        let allCount = try await store.channelCount()
        #expect(allCount == 500)

        let page = try await store.channelIds(offset: 0, limit: 500)
        #expect(page.count == IPTVIndexedCatalogStore.maximumPageChannels)
        #expect(page.first == "ch-0")
        #expect(page.last == "ch-199")

        let next = try await store.channelIds(offset: 200, limit: 200)
        #expect(next.count == 200)
        #expect(next.first == "ch-200")

        let channels = try await store.channels(offset: 0, limit: 10)
        #expect(channels.count == 10)
        #expect(channels[0].name == "Channel 0")
        #expect(channels[0].streamURL != nil)
    }

    @Test("absoluteIndex All et catégorie")
    func absoluteIndexLookup() async throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let snapshot = makeSnapshot(channelCount: 120, categories: 3)
        let store = IPTVIndexedCatalogStore(fingerprint: "test-abs", directory: dir)
        try await store.replace(snapshot)

        #expect(try await store.absoluteIndex(id: "ch-0") == 0)
        #expect(try await store.absoluteIndex(id: "ch-50") == 50)
        #expect(try await store.absoluteIndex(id: "missing") == nil)

        // cat-1 : indices 1, 4, 7… → category_ordinal 0, 1, 2…
        #expect(try await store.absoluteIndex(id: "ch-1", categoryId: "cat-1") == 0)
        #expect(try await store.absoluteIndex(id: "ch-4", categoryId: "cat-1") == 1)
        #expect(try await store.absoluteIndex(id: "ch-0", categoryId: "cat-1") == nil)
    }

    @Test("Pagination par catégorie")
    func categoryPaging() async throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let snapshot = makeSnapshot(channelCount: 120, categories: 3)
        let store = IPTVIndexedCatalogStore(fingerprint: "test-cat", directory: dir)
        try await store.replace(snapshot)

        let catCount = try await store.channelCount(categoryId: "cat-1")
        #expect(catCount == 40)

        let ids = try await store.channelIds(categoryId: "cat-1", offset: 0, limit: 200)
        #expect(ids.count == 40)
        let channels = try await store.channels(categoryId: "cat-1", offset: 0, limit: 200)
        #expect(channels.count == 40)
        #expect(channels.allSatisfy { $0.categoryId == "cat-1" })

        let categories = try await store.categories()
        #expect(categories.map(\.id) == ["cat-0", "cat-1", "cat-2"])
    }

    @Test("channels(ids:) conserve l’ordre et borne à 200")
    func channelsByIdsOrder() async throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let snapshot = makeSnapshot(channelCount: 50, categories: 1)
        let store = IPTVIndexedCatalogStore(fingerprint: "test-ids", directory: dir)
        try await store.replace(snapshot)

        let wanted = ["ch-10", "ch-3", "ch-10", "missing", "ch-40"]
        let loaded = try await store.channels(ids: wanted)
        #expect(loaded.map(\.id) == ["ch-10", "ch-3", "ch-10", "ch-40"])
    }

    @Test("clear efface meta et chaînes")
    func clearEmptiesStore() async throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = IPTVIndexedCatalogStore(fingerprint: "test-clear", directory: dir)
        try await store.replace(makeSnapshot(channelCount: 10, categories: 1))
        try await store.clear()
        #expect(try await store.meta() == nil)
        #expect(try await store.channelCount() == 0)
    }

    @Test("tooLarge si snapshot > plafond injecté")
    func tooLargeGuard() async {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = IPTVIndexedCatalogStore(
            fingerprint: "test-large",
            directory: dir,
            maximumEntries: 5
        )
        let snapshot = makeSnapshot(channelCount: 6, categories: 1)
        do {
            try await store.replace(snapshot)
            Issue.record("replace aurait dû lever tooLarge")
        } catch let error as IPTVIndexedCatalogError {
            #expect(error == .tooLarge)
        } catch {
            Issue.record("erreur inattendue \(error)")
        }
    }

    @Test("Pages SQL locales → ids globaux via IPTVNamespacedID")
    func pageIdsBridgeToNamespacedGlobals() async throws {
        let dir = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = IPTVIndexedCatalogStore(fingerprint: "ns-bridge", directory: dir)
        let snapshot = makeSnapshot(channelCount: 40, categories: 2)
        try await store.replace(snapshot)

        let providerId = "prov-a"
        let localCategory = "cat-0"
        let page = try await store.channelIds(categoryId: localCategory, offset: 0, limit: 10)
        #expect(page.count == 10)
        #expect(page.allSatisfy { !$0.hasPrefix("\(providerId):") })

        let global = page.map { IPTVNamespacedID.global($0, providerId: providerId) }
        #expect(global == page.map { "\(providerId):\($0)" })
        #expect(
            IPTVNamespacedID.localCategory("\(providerId):\(localCategory)", providerId: providerId)
                == localCategory
        )
        let count = try await store.channelCount(
            categoryId: IPTVNamespacedID.localCategory(
                "\(providerId):\(localCategory)",
                providerId: providerId
            )
        )
        #expect(count == 20)
    }

    // MARK: - Helpers

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("IPTVIndexedCatalogStoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    private func makeSnapshot(channelCount: Int, categories: Int) -> IPTVCatalogSnapshot {
        let cats = (0..<categories).map { IPTVCategory(id: "cat-\($0)", name: "Category \($0)") }
        var channels: [IPTVChannel] = []
        channels.reserveCapacity(channelCount)
        for i in 0..<channelCount {
            let cat = cats[i % categories]
            channels.append(
                IPTVChannel(
                    id: "ch-\(i)",
                    name: "Channel \(i)",
                    logoURL: URL(string: "https://example.com/\(i).png"),
                    categoryId: cat.id,
                    streamURL: URL(string: "https://example.com/live/\(i).m3u8"),
                    epgChannelId: "epg-\(i)",
                    providerId: "prov",
                    streamId: "\(i)"
                )
            )
        }
        return IPTVCatalogSnapshot(
            categories: cats,
            channels: channels,
            kind: .m3u,
            maxConnections: 2,
            providerId: "prov"
        )
    }
}
