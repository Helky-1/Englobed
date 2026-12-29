import Foundation
import Testing
@testable import StremioKit

// MARK: - Éligibilité des catalogues à la recherche

@Test func searchEligibilityIncludesCatalogsCallableWithSearchOnly() {
    // Sans extra déclaré : appelable avec `search` seul (ex. Cinemeta « Featured »,
    // qui filtre la recherche sans la déclarer dans son manifeste).
    #expect(AddonCatalog(type: "movie", id: "top").isSearchEligible)
    #expect(AddonCatalog(type: "series", id: "imdbRating", extraSupported: ["genre", "skip"]).isSearchEligible)
    // `search` déclaré optionnel ou requis : appelable dans les deux cas.
    #expect(AddonCatalog(type: "series", id: "top", extraSupported: ["search", "skip"]).isSearchEligible)
    #expect(AddonCatalog(type: "movie", id: "search", extra: [AddonExtra(name: "search", isRequired: true)]).isSearchEligible)
}

@Test func searchEligibilityExcludesCatalogsRequiringOtherExtras() {
    #expect(!AddonCatalog(type: "movie", id: "year", extra: [AddonExtra(name: "genre", isRequired: true)]).isSearchEligible)
    #expect(!AddonCatalog(type: "tv", id: "replays", extra: [AddonExtra(name: "skip", isRequired: true)]).isSearchEligible)
    #expect(!AddonCatalog(type: "series", id: "calendar", extraRequired: ["calendarVideosIds"]).isSearchEligible)
    // `search` requis ne suffit pas si un autre extra l'est aussi.
    #expect(!AddonCatalog(type: "movie", id: "mix", extra: [
        AddonExtra(name: "search", isRequired: true),
        AddonExtra(name: "genre", isRequired: true),
    ]).isSearchEligible)
}

// MARK: - Recherche réseau

private func searchFixture(host: String, catalogs: [AddonCatalog]) -> (addon: InstalledAddon, base: String) {
    let base = "https://\(host)"
    let manifest = AddonManifest(
        id: "com.\(host)",
        name: "Addon",
        version: "1.0.0",
        catalogs: catalogs
    )
    let addon = InstalledAddon(
        transportURL: "\(base)/manifest.json",
        baseURL: base,
        manifest: manifest
    )
    return (addon, base)
}

@Test func searchQueriesCatalogsWithoutDeclaredSearch() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = "search-undeclared-\(UUID().uuidString).example"
    let (addon, base) = searchFixture(host: host, catalogs: [
        // Pas de `search` déclaré : doit être interrogé (Cinemeta « Featured »).
        AddonCatalog(type: "series", id: "imdbRating", name: "Featured"),
        // Extra requis hors `search` : ne doit pas être interrogé.
        AddonCatalog(type: "movie", id: "year", name: "New", extra: [AddonExtra(name: "genre", isRequired: true)]),
    ])
    let featuredURL = AddonURLBuilder.catalog(base: base, type: "series", catalogID: "imdbRating", search: "the")!
    let yearURL = AddonURLBuilder.catalog(base: base, type: "movie", catalogID: "year", search: "the")!
    HomeCatalogHTTPStub.install(featuredURL, status: 200, body: catalogMetasJSON(id: "tt1", name: "The Pitt"))
    HomeCatalogHTTPStub.install(yearURL, status: 200, body: catalogMetasJSON(id: "tt2", name: "Hors sujet"))
    defer {
        HomeCatalogHTTPStub.remove(featuredURL)
        HomeCatalogHTTPStub.remove(yearURL)
    }

    let outcome = await homeCatalogService(cache: cache).search(query: "the", addons: [addon])
    #expect(outcome.metas.map(\.id) == ["tt1"])
    #expect(outcome.failures.isEmpty)
    #expect(HomeCatalogHTTPStub.hitCount(featuredURL) == 1)
    #expect(HomeCatalogHTTPStub.hitCount(yearURL) == 0)
}

@Test func searchRetriesOnceAfterFailure() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = "search-retry-\(UUID().uuidString).example"
    let (addon, base) = searchFixture(host: host, catalogs: [AddonCatalog(type: "movie", id: "top")])
    let url = AddonURLBuilder.catalog(base: base, type: "movie", catalogID: "top", search: "the")!
    HomeCatalogHTTPStub.install(url, status: 500, body: Data())
    defer { HomeCatalogHTTPStub.remove(url) }

    let outcome = await homeCatalogService(cache: cache).search(query: "the", addons: [addon])
    // Échec HTTP persistant : un échec total n'est plus confondu avec un succès vide.
    #expect(outcome.metas.isEmpty)
    #expect(outcome.isTotalFailure)
    #expect(outcome.failures.count == 1)
    #expect(outcome.failures.first?.kind == .http)
    #expect(HomeCatalogHTTPStub.hitCount(url) == 2)
}

@Test func searchMergesInAddonOrderAndDeduplicates() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let (addonA, baseA) = searchFixture(
        host: "search-order-a-\(UUID().uuidString).example",
        catalogs: [AddonCatalog(type: "movie", id: "top")]
    )
    let (addonB, baseB) = searchFixture(
        host: "search-order-b-\(UUID().uuidString).example",
        catalogs: [AddonCatalog(type: "movie", id: "top")]
    )
    let urlA = AddonURLBuilder.catalog(base: baseA, type: "movie", catalogID: "top", search: "the")!
    let urlB = AddonURLBuilder.catalog(base: baseB, type: "movie", catalogID: "top", search: "the")!
    HomeCatalogHTTPStub.install(urlA, status: 200, body: Data(
        "{\"metas\":[{\"id\":\"tt1\",\"type\":\"movie\",\"name\":\"A\"},{\"id\":\"tt2\",\"type\":\"movie\",\"name\":\"B\"}]}".utf8
    ))
    HomeCatalogHTTPStub.install(urlB, status: 200, body: Data(
        "{\"metas\":[{\"id\":\"tt2\",\"type\":\"movie\",\"name\":\"B bis\"},{\"id\":\"tt3\",\"type\":\"movie\",\"name\":\"C\"}]}".utf8
    ))
    defer {
        HomeCatalogHTTPStub.remove(urlA)
        HomeCatalogHTTPStub.remove(urlB)
    }

    let outcome = await homeCatalogService(cache: cache).search(query: "the", addons: [addonA, addonB])
    #expect(outcome.metas.map(\.id) == ["tt1", "tt2", "tt3"])
    #expect(outcome.failures.isEmpty)
    // Premier addon gagnant sur les ids dupliqués.
    #expect(outcome.metas.map(\.name) == ["A", "B", "C"])
}

@Test func searchRespectsPerHostConcurrencyGate() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let host = "search-gate-\(UUID().uuidString).example"
    let (addon, base) = searchFixture(host: host, catalogs: [
        AddonCatalog(type: "movie", id: "a"),
        AddonCatalog(type: "movie", id: "b"),
    ])
    let urlA = AddonURLBuilder.catalog(base: base, type: "movie", catalogID: "a", search: "the")!
    let urlB = AddonURLBuilder.catalog(base: base, type: "movie", catalogID: "b", search: "the")!
    let holdA = YieldGate()
    let holdB = YieldGate()
    HomeCatalogHTTPStub.install(urlA, status: 200, body: catalogMetasJSON(id: "a", name: "A")) {
        await holdA.wait()
    }
    HomeCatalogHTTPStub.install(urlB, status: 200, body: catalogMetasJSON(id: "b", name: "B")) {
        await holdB.wait()
    }
    defer {
        holdA.release()
        holdB.release()
        HomeCatalogHTTPStub.remove(urlA)
        HomeCatalogHTTPStub.remove(urlB)
    }

    let policy = HomeCatalogFetchPolicy(
        globalConcurrency: 4,
        perHostConcurrency: 1,
        timeout: 5,
        retryFailedOnce: false
    )
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [HomeCatalogHTTPStub.self]
    let service = LiveCatalogService(
        session: URLSession(configuration: config),
        timeout: 5,
        homePolicy: policy,
        cache: cache
    )

    let finished = Task { await service.search(query: "the", addons: [addon]) }
    // Les deux requêtes sont retenues : avec perHost = 1, une seule peut démarrer
    // (peu importe laquelle, l'ordonnancement des tâches n'est pas garanti).
    var firstStarted: URL?
    for _ in 0..<20 {
        let a = HomeCatalogHTTPStub.hitCount(urlA)
        let b = HomeCatalogHTTPStub.hitCount(urlB)
        if a + b == 1 {
            firstStarted = a == 1 ? urlA : urlB
            break
        }
        try? await Task.sleep(for: .milliseconds(100))
    }
    #expect(firstStarted != nil)
    // Tant que le créneau est tenu, l'autre catalogue (même hôte) ne doit pas partir.
    try? await Task.sleep(for: .milliseconds(200))
    let other = firstStarted == urlA ? urlB : urlA
    #expect(HomeCatalogHTTPStub.hitCount(other) == 0)
    holdA.release()
    holdB.release()
    let outcome = await finished.value
    #expect(outcome.metas.map(\.id).sorted() == ["a", "b"])
}
