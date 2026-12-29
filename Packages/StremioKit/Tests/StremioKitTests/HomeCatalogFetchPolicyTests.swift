import Foundation
import Testing
@testable import StremioKit

@Test func homeCatalogFetchPolicyDefaults() {
    let policy = HomeCatalogFetchPolicy.home
    #expect(policy.globalConcurrency == 6)
    #expect(policy.perHostConcurrency == 2)
    #expect(policy.timeout == 8)
    #expect(policy.retryFailedOnce)
}

@Test func homeCatalogSlotMergeKeepsStableOrder() {
    let placeholders = ["a", "b", "c", "d"]
    let arrived = ["c": true, "a": true, "b": true]
    let unavailable: Set = ["b"]
    let visible = HomeCatalogSlotMerge.visibleRowIDs(
        placeholderIDs: placeholders,
        arrivedByID: arrived,
        unavailableIDs: unavailable
    )
    #expect(visible == ["a", "c"])
}

@Test func homeCatalogSlotMergeKeepsUnavailableSlotsWhenAsked() {
    let left = HomeCatalogSlotMerge.placeholdersAfterResolution(
        placeholderIDs: ["a", "b", "c"],
        unavailableIDs: ["b"],
        arrivedIDs: ["a"],
        keepUnavailable: true
    )
    #expect(left == ["b", "c"])

    let dropped = HomeCatalogSlotMerge.placeholdersAfterResolution(
        placeholderIDs: ["a", "b", "c"],
        unavailableIDs: ["b"],
        arrivedIDs: ["a"],
        keepUnavailable: false
    )
    #expect(dropped == ["c"])
}

@Test func homeCatalogCanStartNetworkRespectsHostCap() {
    let policy = HomeCatalogFetchPolicy(globalConcurrency: 4, perHostConcurrency: 1, timeout: 8)
    #expect(HomeCatalogSlotMerge.canStartNetwork(host: "a", globalInFlight: 0, hostInFlight: 0, policy: policy))
    #expect(!HomeCatalogSlotMerge.canStartNetwork(host: "a", globalInFlight: 0, hostInFlight: 1, policy: policy))
    #expect(HomeCatalogSlotMerge.canStartNetwork(host: "b", globalInFlight: 1, hostInFlight: 0, policy: policy))
    #expect(!HomeCatalogSlotMerge.canStartNetwork(host: "b", globalInFlight: 4, hostInFlight: 0, policy: policy))
}

@Test func homeRowsStreamFastHostNotBlockedBySlowHost() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }

    let slowHost = "slow-\(UUID().uuidString).example"
    let fastHost = "fast-\(UUID().uuidString).example"
    let slow = homeCatalogFixture(host: slowHost)
    let fast = homeCatalogFixture(host: fastHost)

    let slowGate = YieldGate()
    let fastSeen = YieldGate()
    HomeCatalogHTTPStub.install(
        slow.url,
        status: 200,
        body: catalogMetasJSON(id: "slow", name: "Slow")
    ) {
        await slowGate.wait()
    }
    HomeCatalogHTTPStub.install(
        fast.url,
        status: 200,
        body: catalogMetasJSON(id: "fast", name: "Fast")
    )
    defer {
        slowGate.release()
        HomeCatalogHTTPStub.remove(slow.url)
        HomeCatalogHTTPStub.remove(fast.url)
    }

    // global=2 mais 2 jobs sur l’hôte lent auraient monopolisé l’ancienne file FIFO.
    // Ici perHost=1 : le rapide doit passer pendant que le lent tient un seul créneau.
    let policy = HomeCatalogFetchPolicy(
        globalConcurrency: 2,
        perHostConcurrency: 1,
        timeout: 5,
        retryFailedOnce: false
    )
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [HomeCatalogHTTPStub.self]
    let session = URLSession(configuration: config)
    let service = LiveCatalogService(session: session, timeout: 5, homePolicy: policy, cache: cache)

    let log = HomeRowLog()
    let finished = Task {
        for await item in service.homeRowsStream(addons: [slow.addon, fast.addon]) where item.hasItems {
            log.add(order: item.order, ids: item.row.metas.map(\.id))
            if item.row.metas.map(\.id) == ["fast"] {
                fastSeen.release()
            }
        }
    }

    let sawFastFirst = await fastSeen.wait(timeout: .seconds(2))
    #expect(sawFastFirst)
    #expect(log.snapshot().first?.ids == ["fast"])
    slowGate.release()
    await finished.value
    let ids = log.snapshot().map(\.ids)
    #expect(ids.contains(["fast"]))
    #expect(ids.contains(["slow"]))
}

@Test func homeRowsStreamEmitsEmptyForEmptyNetwork() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = homeCatalogFixture(host: "empty-\(UUID().uuidString).example")
    HomeCatalogHTTPStub.install(fixture.url, status: 200, body: Data("{\"metas\":[]}".utf8))
    defer { HomeCatalogHTTPStub.remove(fixture.url) }

    let policy = HomeCatalogFetchPolicy(
        globalConcurrency: 2,
        perHostConcurrency: 1,
        timeout: 5,
        retryFailedOnce: false
    )
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [HomeCatalogHTTPStub.self]
    let session = URLSession(configuration: config)
    let service = LiveCatalogService(session: session, timeout: 5, homePolicy: policy, cache: cache)

    var emissions: [HomeCatalogEmission] = []
    for await item in service.homeRowsStream(addons: [fixture.addon]) {
        emissions.append(item)
    }
    #expect(emissions.count == 1)
    #expect(emissions[0].source == .empty)
    #expect(!emissions[0].hasItems)
    #expect(emissions[0].detail != nil)
}

@Test func homeRowsStreamEmitsFailedForHTTPError() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }
    let fixture = homeCatalogFixture(host: "http-fail-\(UUID().uuidString).example")
    HomeCatalogHTTPStub.install(fixture.url, status: 503, body: Data())
    defer { HomeCatalogHTTPStub.remove(fixture.url) }

    let policy = HomeCatalogFetchPolicy(
        globalConcurrency: 2,
        perHostConcurrency: 1,
        timeout: 5,
        retryFailedOnce: false
    )
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [HomeCatalogHTTPStub.self]
    let session = URLSession(configuration: config)
    let service = LiveCatalogService(session: session, timeout: 5, homePolicy: policy, cache: cache)

    var emissions: [HomeCatalogEmission] = []
    for await item in service.homeRowsStream(addons: [fixture.addon]) {
        emissions.append(item)
    }
    #expect(emissions.count == 1)
    #expect(emissions[0].source == .failed)
    #expect(emissions[0].detail == "HTTP 503")
}

@Test func homeRowsReportTracksLoadedEmptyFailedAndPending() {
    let manifest = AddonManifest(
        id: "com.report",
        name: "ReportAddon",
        version: "1.0.0",
        catalogs: [
            AddonCatalog(type: "movie", id: "top", name: "Top"),
            AddonCatalog(type: "series", id: "new", name: "New"),
            AddonCatalog(
                type: "movie",
                id: "search",
                name: "Search",
                extra: [AddonExtra(name: "search", isRequired: true)]
            ),
        ]
    )
    let addon = InstalledAddon(
        transportURL: "https://report.example/manifest.json",
        baseURL: "https://report.example",
        manifest: manifest
    )
    var lines = HomeRowsReport.seed(addons: [addon])
    #expect(lines.count == 2)
    #expect(lines.map(\.status) == [.pending, .pending])

    let loaded = HomeCatalogEmission(
        order: 0,
        row: CatalogRow(
            id: "com.report:movie:top",
            title: "Top",
            addonID: "com.report",
            addonName: "ReportAddon",
            baseURL: "https://report.example",
            catalogType: "movie",
            catalogID: "top",
            metas: [StremioMeta(id: "tt1", type: "movie", name: "One")]
        ),
        source: .network
    )
    lines = HomeRowsReport.updating(lines, with: loaded)
    #expect(lines[0].status == .loaded)
    #expect(lines[0].itemCount == 1)

    let empty = HomeCatalogEmission(
        order: 1,
        row: CatalogRow(
            id: "com.report:series:new",
            title: "New",
            addonID: "com.report",
            addonName: "ReportAddon",
            baseURL: "https://report.example",
            catalogType: "series",
            catalogID: "new",
            metas: []
        ),
        source: .empty,
        detail: "réponse réseau sans metas"
    )
    lines = HomeRowsReport.updating(lines, with: empty)
    #expect(lines[1].status == .empty)
    #expect(lines[1].reason == "réponse réseau sans metas")

    // Simule un 3ᵉ slot jamais émis.
    lines.append(HomeRowReportLine(id: "x:movie:miss", title: "Miss", addonName: "X"))
    lines = HomeRowsReport.finalizePending(lines)
    #expect(lines[2].status == .failed)
    #expect(lines[2].reason == "non reçu en fin de flux")

    let text = HomeRowsReport.text(from: lines)
    #expect(text.contains("chargées=1"))
    #expect(text.contains("vides=1"))
    #expect(text.contains("échecs=1"))
    #expect(text.contains("chargée (1)"))
    #expect(text.contains("vide"))
    #expect(text.contains("échec"))
}

@Test func homeRowsStreamCancellationStopsFurtherEmissions() async {
    let (cache, root) = isolatedCatalogCache()
    defer { try? FileManager.default.removeItem(at: root) }

    let host = "cancel-\(UUID().uuidString).example"
    let fixture = homeCatalogFixture(host: host)
    let hold = YieldGate()
    HomeCatalogHTTPStub.install(
        fixture.url,
        status: 200,
        body: catalogMetasJSON(id: "x", name: "X")
    ) {
        await hold.wait()
    }
    defer {
        hold.release()
        HomeCatalogHTTPStub.remove(fixture.url)
    }

    let policy = HomeCatalogFetchPolicy(
        globalConcurrency: 2,
        perHostConcurrency: 1,
        timeout: 5,
        retryFailedOnce: false
    )
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [HomeCatalogHTTPStub.self]
    let session = URLSession(configuration: config)
    let service = LiveCatalogService(session: session, timeout: 5, homePolicy: policy, cache: cache)

    let stream = service.homeRowsStream(addons: [fixture.addon])
    let consumer = Task {
        var count = 0
        for await item in stream where item.hasItems {
            count += 1
        }
        return count
    }
    try? await Task.sleep(for: .milliseconds(80))
    consumer.cancel()
    hold.release()
    let count = await consumer.value
    #expect(count == 0)
}