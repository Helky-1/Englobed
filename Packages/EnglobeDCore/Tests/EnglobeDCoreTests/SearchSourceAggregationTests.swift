import Foundation
import Testing
@testable import EnglobeDCore

private enum Src: String, Hashable {
    case iptv, stremio, twitch
}

private func makeAggregation() -> SearchSourceAggregation<Src, String> {
    SearchSourceAggregation(sources: [.iptv, .stremio, .twitch])
}

@Test func displayOrderIsFixedRegardlessOfArrivalOrder() {
    var aggregation = makeAggregation()
    aggregation.beginQuery(token: 1)
    #expect(aggregation.respond(source: .twitch, token: 1, items: ["t1"]))
    #expect(aggregation.mergedItems == ["t1"])
    #expect(aggregation.respond(source: .iptv, token: 1, items: ["i1"]))
    #expect(aggregation.respond(source: .stremio, token: 1, items: ["s1", "s2"]))
    // Ordre d'affichage fixe : iptv, stremio, twitch — pas l'ordre d'arrivée.
    #expect(aggregation.mergedItems == ["i1", "s1", "s2", "t1"])
    #expect(aggregation.isComplete)
    #expect(!aggregation.queryInFlight)
}

@Test func staleResponseIsIgnored() {
    var aggregation = makeAggregation()
    aggregation.beginQuery(token: 1)
    // Mauvais token : ignorée.
    #expect(!aggregation.respond(source: .iptv, token: 2, items: ["x"]))
    #expect(aggregation.items(for: .iptv).isEmpty)
    #expect(aggregation.respond(source: .iptv, token: 1, items: ["i1"]))
    #expect(aggregation.respond(source: .stremio, token: 1, items: []))
    #expect(aggregation.respond(source: .twitch, token: 1, items: []))
    #expect(aggregation.isComplete)
    // Réponse après la fin de la requête : ignorée.
    #expect(!aggregation.respond(source: .iptv, token: 1, items: ["i2"]))
    #expect(aggregation.items(for: .iptv) == ["i1"])
    // Encore un autre token : ignorée.
    #expect(!aggregation.respond(source: .iptv, token: 0, items: []))
}

@Test func newQueryKeepsOldItemsUntilEachSourceResponds() {
    var aggregation = makeAggregation()
    aggregation.beginQuery(token: 1)
    aggregation.respond(source: .iptv, token: 1, items: ["i1"])
    aggregation.respond(source: .stremio, token: 1, items: ["s1"])
    aggregation.respond(source: .twitch, token: 1, items: ["t1"])

    aggregation.beginQuery(token: 2)
    // SWR : les anciens éléments restent affichés, toutes les sources en attente.
    #expect(aggregation.mergedItems == ["i1", "s1", "t1"])
    #expect(aggregation.queryInFlight)
    #expect(!aggregation.isComplete)

    aggregation.respond(source: .stremio, token: 2, items: ["s2"])
    // Seule la source ayant répondu est remplacée.
    #expect(aggregation.mergedItems == ["i1", "s2", "t1"])

    // Réponse de l'ancienne requête : ignorée.
    #expect(!aggregation.respond(source: .iptv, token: 1, items: ["iX"]))
    #expect(aggregation.items(for: .iptv) == ["i1"])

    aggregation.respond(source: .iptv, token: 2, items: [])
    aggregation.respond(source: .twitch, token: 2, items: [])
    // Toutes les réponses reçues : plus rien de l'ancienne requête.
    #expect(aggregation.isComplete)
    #expect(aggregation.mergedItems == ["s2"])
}

@Test func newQueryBeforeTheEnd() {
    var aggregation = makeAggregation()
    aggregation.beginQuery(token: 1)
    aggregation.respond(source: .iptv, token: 1, items: ["i1"])
    // Nouvelle requête avant que les autres sources aient répondu.
    aggregation.beginQuery(token: 2)
    #expect(aggregation.queryInFlight)
    #expect(aggregation.mergedItems == ["i1"])
    // La réponse périmée de stremio (ancien token) est ignorée.
    #expect(!aggregation.respond(source: .stremio, token: 1, items: ["s1"]))
    #expect(aggregation.items(for: .stremio).isEmpty)

    aggregation.respond(source: .stremio, token: 2, items: ["s2"])
    aggregation.respond(source: .twitch, token: 2, items: ["t2"])
    aggregation.respond(source: .iptv, token: 2, items: ["i2"])
    #expect(aggregation.isComplete)
    #expect(aggregation.mergedItems == ["i2", "s2", "t2"])
}

@Test func allEmptyResponsesCompleteWithNoItems() {
    var aggregation = makeAggregation()
    aggregation.beginQuery(token: 1)
    for source in [Src.iptv, .stremio, .twitch] {
        aggregation.respond(source: source, token: 1, items: [])
    }
    #expect(aggregation.isComplete)
    #expect(!aggregation.queryInFlight)
    #expect(aggregation.mergedItems.isEmpty)
}

@Test func failedSourceClearsItsOldItems() {
    var aggregation = makeAggregation()
    aggregation.beginQuery(token: 1)
    aggregation.respond(source: .iptv, token: 1, items: ["i1"])
    aggregation.respond(source: .stremio, token: 1, items: ["s1"])
    aggregation.respond(source: .twitch, token: 1, items: ["t1"])

    aggregation.beginQuery(token: 2)
    // iptv échoue : répond une liste vide → ses anciens éléments sont remplacés.
    aggregation.respond(source: .iptv, token: 2, items: [])
    #expect(aggregation.items(for: .iptv).isEmpty)
    #expect(aggregation.mergedItems == ["s1", "t1"])
    #expect(!aggregation.isComplete)

    aggregation.respond(source: .stremio, token: 2, items: ["s2"])
    aggregation.respond(source: .twitch, token: 2, items: [])
    #expect(aggregation.isComplete)
    #expect(aggregation.mergedItems == ["s2"])
}

@Test func resetClearsEverything() {
    var aggregation = makeAggregation()
    aggregation.beginQuery(token: 1)
    aggregation.respond(source: .iptv, token: 1, items: ["i1"])
    aggregation.reset(token: 2)
    #expect(aggregation.mergedItems.isEmpty)
    #expect(!aggregation.queryInFlight)
    #expect(!aggregation.isComplete)
    // Plus de requête en cours : toute réponse est ignorée.
    #expect(!aggregation.respond(source: .iptv, token: 1, items: ["iX"]))
    #expect(!aggregation.respond(source: .iptv, token: 2, items: ["iX"]))
}
