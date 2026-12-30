import Foundation
import Testing
@testable import StremioKit

@Test func homeRowsStreamSkipsIneligibleAndHonorsConcurrencyCap() async {
    #expect(LiveCatalogService.homeFetchConcurrency == 6)
    #expect(HomeCatalogFetchPolicy.home.timeout == 8)
    #expect(HomeCatalogFetchPolicy.home.perHostConcurrency == 2)
    #expect(LiveAddonRepository.manifestFetchConcurrency == 6)

    let searchOnly = AddonManifest(
        id: "com.example.search",
        name: "SearchOnly",
        version: "1.0.0",
        catalogs: [
            AddonCatalog(
                type: "movie",
                id: "search",
                name: "Search",
                extra: [AddonExtra(name: "search", isRequired: true)]
            ),
            // Eligible (y compris type tv) : sans serveur mock → failed (pas de rangée avec items).
            AddonCatalog(type: "tv", id: "live", name: "Live"),
        ]
    )
    let addon = InstalledAddon(
        transportURL: "https://addon.example/manifest.json",
        baseURL: "https://addon.example",
        manifest: searchOnly
    )
    let service = LiveCatalogService(homeConcurrency: 2)
    var withItems = 0
    var failed = 0
    for await emission in service.homeRowsStream(addons: [addon]) {
        if emission.hasItems { withItems += 1 }
        if emission.source == .failed { failed += 1 }
    }
    #expect(withItems == 0)
    #expect(failed == 1)
}

private func collectHomeRows(
    _ stream: AsyncStream<HomeCatalogEmission>,
    timeout: Duration = .seconds(2),
    includeUnavailable: Bool = false
) async -> [(order: Int, ids: [String])]? {
    let log = HomeRowLog()
    return await withTaskGroup(of: [(order: Int, ids: [String])]?.self) { group in
        group.addTask {
            for await item in stream {
                if item.hasItems || includeUnavailable {
                    log.add(order: item.order, ids: item.row.metas.map(\.id))
                }
            }
            return log.snapshot()
        }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first ?? nil
    }
}

@Test func homeRowsStreamEmitsStaleThenFresh() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = "stale-fresh-\(UUID().uuidString).example"
    let fixture = homeCatalogFixture(host: host)
    cache.store(
        fixture.url,
        metas: [StremioMeta(id: "stale", type: "movie", name: "Stale")],
        at: Date().addingTimeInterval(-11 * 60)
    )
    let network = YieldGate()
    let firstRow = YieldGate()
    HomeCatalogHTTPStub.install(
        fixture.url,
        status: 200,
        body: catalogMetasJSON(id: "fresh", name: "Fresh")
    ) {
        await network.wait()
    }
    defer {
        network.release()
        HomeCatalogHTTPStub.remove(fixture.url)
    }

    let log = HomeRowLog()
    let service = homeCatalogService(cache: cache)
    let finished = Task {
        for await item in service.homeRowsStream(addons: [fixture.addon]) {
            log.add(order: item.order, ids: item.row.metas.map(\.id))
            if log.snapshot().count == 1 {
                firstRow.release()
            }
        }
    }
    let sawStale = await firstRow.wait(timeout: .seconds(2))
    #expect(sawStale)
    #expect(log.snapshot().map(\.ids) == [["stale"]])
    network.release()
    await finished.value
    #expect(log.snapshot().map(\.ids) == [["stale"], ["fresh"]])
    #expect(log.snapshot().map(\.order) == [0, 0])
}

@Test func homeRowsStreamKeepsStaleWhenNetworkFails() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = homeCatalogFixture(host: "stale-fail-\(UUID().uuidString).example")
    cache.store(
        fixture.url,
        metas: [StremioMeta(id: "stale", type: "movie", name: "Stale")],
        at: Date().addingTimeInterval(-11 * 60)
    )
    HomeCatalogHTTPStub.install(fixture.url, status: 500, body: Data())
    defer { HomeCatalogHTTPStub.remove(fixture.url) }

    let rows = await collectHomeRows(homeCatalogService(cache: cache).homeRowsStream(addons: [fixture.addon]))
    #expect(rows?.map(\.ids) == [["stale"]])
}

@Test func homeRowsStreamEmitsFreshCacheOnce() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = homeCatalogFixture(host: "fresh-\(UUID().uuidString).example")
    cache.store(
        fixture.url,
        metas: [StremioMeta(id: "fresh", type: "movie", name: "Fresh")],
        at: Date()
    )
    let network = YieldGate()
    HomeCatalogHTTPStub.install(
        fixture.url,
        status: 200,
        body: catalogMetasJSON(id: "other", name: "Other")
    ) {
        await network.wait()
    }
    defer {
        network.release()
        HomeCatalogHTTPStub.remove(fixture.url)
    }

    let rows = await collectHomeRows(homeCatalogService(cache: cache).homeRowsStream(addons: [fixture.addon]))
    #expect(rows?.map(\.ids) == [["fresh"]])
    #expect(HomeCatalogHTTPStub.hitCount(fixture.url) == 0)
}

@Test func homeRowsStreamWithoutCacheYieldsNetworkResult() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let ok = homeCatalogFixture(host: "miss-\(UUID().uuidString).example")
    HomeCatalogHTTPStub.install(ok.url, status: 200, body: catalogMetasJSON(id: "net", name: "Net"))
    defer { HomeCatalogHTTPStub.remove(ok.url) }

    let rows = await collectHomeRows(homeCatalogService(cache: cache).homeRowsStream(addons: [ok.addon]))
    #expect(rows?.map(\.ids) == [["net"]])

    let (emptyCache, emptyRoot) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: emptyRoot) }
    let fail = homeCatalogFixture(host: "miss-fail-\(UUID().uuidString).example")
    HomeCatalogHTTPStub.install(fail.url, status: 500, body: Data())
    defer { HomeCatalogHTTPStub.remove(fail.url) }
    let none = await collectHomeRows(homeCatalogService(cache: emptyCache).homeRowsStream(addons: [fail.addon]))
    #expect(none?.isEmpty == true)
}
