import Foundation
import Testing
@testable import StremioKit

// MARK: - AddonFailure

@Test func addonFailureCancellationIsNotDisplayable() {
    let cancelled = AddonFailure(addonID: "a", addonName: "A", kind: .cancelled, detail: "annulé")
    #expect(cancelled.isCancellation)
    #expect(!cancelled.isRetryable)

    let network = AddonFailure(addonID: "a", addonName: "A", kind: .network, detail: "timeout")
    #expect(!network.isCancellation)
    #expect(network.isRetryable)

    let http = AddonFailure(addonID: "a", addonName: "A", kind: .http, detail: "HTTP 500")
    #expect(http.isRetryable)

    let decoding = AddonFailure(addonID: "a", addonName: "A", kind: .decoding, detail: "JSON invalide")
    #expect(!decoding.isRetryable)

    let invalidURL = AddonFailure(addonID: "a", addonName: "A", kind: .invalidURL)
    #expect(!invalidURL.isRetryable)
}

@Test func addonFailureFromMapsURLError() {
    let timeout = AddonFailure.from(URLError(.timedOut), addonID: "a", addonName: "A")
    #expect(timeout.kind == .network)
    #expect(timeout.detail == "timeout")

    let cancelled = AddonFailure.from(URLError(.cancelled), addonID: "a", addonName: "A")
    #expect(cancelled.kind == .cancelled)
    #expect(cancelled.isCancellation)

    let offline = AddonFailure.from(URLError(.notConnectedToInternet), addonID: "a", addonName: "A")
    #expect(offline.kind == .network)
    #expect(offline.detail == "hors ligne")
}

@Test func addonFailureFromMapsCancellationAndDecoding() {
    let cancelled = AddonFailure.from(CancellationError(), addonID: "a", addonName: "A")
    #expect(cancelled.kind == .cancelled)

    let decoding = AddonFailure.from(
        DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "bad")),
        addonID: "a",
        addonName: "A"
    )
    #expect(decoding.kind == .decoding)
}

// MARK: - CatalogPageOutcome

@Test func catalogPageOutcomeDistinguishesEmptySuccessFromFailure() {
    let empty = CatalogPageOutcome.success([])
    #expect(empty.isSuccess)
    #expect(empty.metas.isEmpty)
    #expect(empty.failure == nil)

    let failure = CatalogPageOutcome.failure(AddonFailure(addonID: "a", addonName: "A", kind: .http, detail: "HTTP 500"))
    #expect(!failure.isSuccess)
    #expect(failure.metas.isEmpty)
    #expect(failure.failure?.kind == .http)
}

// MARK: - CatalogSearchOutcome

@Test func catalogSearchOutcomeNoSource() {
    let outcome = CatalogSearchOutcome(metas: [], failures: [], queriedCount: 0, succeededCount: 0)
    #expect(outcome.hasNoSource)
    #expect(!outcome.isTotalFailure)
    #expect(!outcome.isPartial)
    #expect(!outcome.isEmptySuccess)
}

@Test func catalogSearchOutcomeEmptySuccess() {
    let outcome = CatalogSearchOutcome(metas: [], failures: [], queriedCount: 2, succeededCount: 2)
    #expect(outcome.isEmptySuccess)
    #expect(!outcome.isTotalFailure)
    #expect(!outcome.isPartial)
}

@Test func catalogSearchOutcomeTotalFailure() {
    let failures = [
        AddonFailure(addonID: "a", addonName: "A", kind: .http, detail: "HTTP 500"),
        AddonFailure(addonID: "b", addonName: "B", kind: .network, detail: "timeout"),
    ]
    let outcome = CatalogSearchOutcome(metas: [], failures: failures, queriedCount: 2, succeededCount: 0)
    #expect(outcome.isTotalFailure)
    #expect(!outcome.isPartial)
    #expect(!outcome.isEmptySuccess)
    #expect(outcome.displayableFailures.count == 2)
}

@Test func catalogSearchOutcomePartialKeepsResults() {
    let meta = StremioMeta(id: "tt1", type: "movie", name: "One")
    let failures = [AddonFailure(addonID: "b", addonName: "B", kind: .network, detail: "timeout")]
    let outcome = CatalogSearchOutcome(metas: [meta], failures: failures, queriedCount: 2, succeededCount: 1)
    #expect(outcome.isPartial)
    #expect(!outcome.isTotalFailure)
    #expect(outcome.metas.count == 1)
}

@Test func catalogSearchOutcomeCancellationNotDisplayable() {
    let failures = [AddonFailure(addonID: "a", addonName: "A", kind: .cancelled, detail: "annulé")]
    let outcome = CatalogSearchOutcome(metas: [], failures: failures, queriedCount: 1, succeededCount: 0)
    #expect(outcome.displayableFailures.isEmpty)
}

// MARK: - SubtitleOutcome

@Test func subtitleOutcomeDistinguishesEmptyFromFailure() {
    let empty = SubtitleOutcome(subtitles: [], failures: [], queriedCount: 1, succeededCount: 1)
    #expect(empty.isEmptySuccess)
    #expect(!empty.isTotalFailure)

    let failure = SubtitleOutcome(
        subtitles: [],
        failures: [AddonFailure(addonID: "a", addonName: "A", kind: .http, detail: "HTTP 404")],
        queriedCount: 1,
        succeededCount: 0
    )
    #expect(failure.isTotalFailure)
    #expect(!failure.isEmptySuccess)

    let noSource = SubtitleOutcome(subtitles: [], failures: [], queriedCount: 0, succeededCount: 0)
    #expect(noSource.hasNoSource)
}

// MARK: - Recherche : succès partiel conservé (intégration via stub HTTP)

@Test func searchKeepsPartialResultsAndSurfacesFailure() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }

    let baseA = "https://partial-a-\(UUID().uuidString).example"
    let baseB = "https://partial-b-\(UUID().uuidString).example"
    let addonA = InstalledAddon(
        transportURL: "\(baseA)/manifest.json",
        baseURL: baseA,
        manifest: AddonManifest(
            id: "com.partial.a",
            name: "AddonA",
            version: "1.0.0",
            catalogs: [AddonCatalog(type: "movie", id: "top", name: "Top")]
        )
    )
    let addonB = InstalledAddon(
        transportURL: "\(baseB)/manifest.json",
        baseURL: baseB,
        manifest: AddonManifest(
            id: "com.partial.b",
            name: "AddonB",
            version: "1.0.0",
            catalogs: [AddonCatalog(type: "movie", id: "top", name: "Top")]
        )
    )
    let urlA = AddonURLBuilder.catalog(base: baseA, type: "movie", catalogID: "top", search: "the")!
    let urlB = AddonURLBuilder.catalog(base: baseB, type: "movie", catalogID: "top", search: "the")!
    HomeCatalogHTTPStub.install(urlA, status: 200, body: catalogMetasJSON(id: "tt1", name: "A"))
    HomeCatalogHTTPStub.install(urlB, status: 500, body: Data())
    defer {
        HomeCatalogHTTPStub.remove(urlA)
        HomeCatalogHTTPStub.remove(urlB)
    }

    let outcome = await homeCatalogService(cache: cache).search(query: "the", addons: [addonA, addonB])
    // L'addon qui répond conserve ses résultats ; celui qui échoue est signalé, sans tout faire échouer.
    #expect(outcome.metas.map(\.id) == ["tt1"])
    #expect(outcome.isPartial)
    #expect(!outcome.isTotalFailure)
    #expect(outcome.queriedCount == 2)
    #expect(outcome.succeededCount == 1)
    #expect(outcome.failures.count == 1)
    #expect(outcome.failures.first?.addonID == addonB.id)
    #expect(outcome.failures.first?.kind == .http)
}
