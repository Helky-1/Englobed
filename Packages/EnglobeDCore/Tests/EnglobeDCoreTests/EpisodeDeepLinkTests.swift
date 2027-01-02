import Foundation
import Testing
@testable import EnglobeDCore

@Test func splitsEpisodeIDIntoSeriesAndEpisode() {
    let target = EpisodeDeepLink.target(episodeID: "tt123:1:2")
    #expect(target == EpisodeDeepLink.Target(seriesID: "tt123", episodeID: "tt123:1:2"))
}

@Test func splitsSeriesIDsContainingColons() {
    let target = EpisodeDeepLink.target(episodeID: "kitsu:123:4:5")
    #expect(target == EpisodeDeepLink.Target(seriesID: "kitsu:123", episodeID: "kitsu:123:4:5"))
    let tmdb = EpisodeDeepLink.target(episodeID: "tmdb:42:1:2")
    #expect(tmdb == EpisodeDeepLink.Target(seriesID: "tmdb:42", episodeID: "tmdb:42:1:2"))
}

@Test func kitsuThreeSegmentsLastIsEpisode() {
    // `kitsu:ID:E` : sans paramètre, le dernier segment est l'épisode (pas une saison).
    let target = EpisodeDeepLink.target(episodeID: "kitsu:123:5")
    #expect(target == EpisodeDeepLink.Target(seriesID: "kitsu:123", episodeID: "kitsu:123:5"))
    // Préfixe insensible à la casse.
    #expect(EpisodeDeepLink.target(episodeID: "Kitsu:123:5")?.seriesID == "Kitsu:123")
    // 3 segments non Kitsu : règle actuelle (deux derniers segments numériques).
    #expect(EpisodeDeepLink.target(episodeID: "tt123:1:2")?.seriesID == "tt123")
    #expect(EpisodeDeepLink.target(episodeID: "tmdb:42:5")?.seriesID == "tmdb")
}

@Test func explicitSeriesIDWins() {
    // Le paramètre `series` du lien Top Shelf prime sur la déduction.
    let target = EpisodeDeepLink.target(episodeID: "kitsu:123:5", seriesID: "kitsu:123")
    #expect(target == EpisodeDeepLink.Target(seriesID: "kitsu:123", episodeID: "kitsu:123:5"))
    // Y compris quand la déduction donnerait autre chose.
    let overridden = EpisodeDeepLink.target(episodeID: "tt123:1:2", seriesID: "tmdb:42")
    #expect(overridden == EpisodeDeepLink.Target(seriesID: "tmdb:42", episodeID: "tt123:1:2"))
    // Série explicite vide : retour à la déduction.
    #expect(EpisodeDeepLink.target(episodeID: "tt123:1:2", seriesID: "")?.seriesID == "tt123")
    #expect(EpisodeDeepLink.target(episodeID: "tt123:1:2", seriesID: nil)?.seriesID == "tt123")
}

@Test func rejectsIDsThatAreNotEpisodes() {
    #expect(EpisodeDeepLink.target(episodeID: "tt123") == nil)
    #expect(EpisodeDeepLink.target(episodeID: "tt123:1") == nil)
    #expect(EpisodeDeepLink.target(episodeID: "tt123:abc:2") == nil)
    #expect(EpisodeDeepLink.target(episodeID: "tt123:1:abc") == nil)
    #expect(EpisodeDeepLink.target(episodeID: ":1:2") == nil)
    #expect(EpisodeDeepLink.target(episodeID: "") == nil)
}

@Test func findsEpisodeByExactID() {
    let episodes = ["tt123:1:1", "tt123:1:2", "tt123:1:3"]
    #expect(EpisodeDeepLink.episodeIndex(in: episodes, receivedID: "tt123:1:2", ids: { [$0] }) == 1)
    #expect(EpisodeDeepLink.episodeIndex(in: episodes, receivedID: "tt123:1:9", ids: { [$0] }) == nil)
    #expect(EpisodeDeepLink.episodeIndex(in: [], receivedID: "tt123:1:2", ids: { [$0] }) == nil)
}

@Test func findsEpisodeByAnyCandidateID() {
    struct Episode {
        let id: String
        let sharedID: String
    }
    let episodes = [
        Episode(id: "local-1", sharedID: "tt123:1:1"),
        Episode(id: "local-2", sharedID: "tt123:1:2"),
    ]
    #expect(
        EpisodeDeepLink.episodeIndex(in: episodes, receivedID: "tt123:1:2", ids: { [$0.id, $0.sharedID] }) == 1
    )
    #expect(
        EpisodeDeepLink.episodeIndex(in: episodes, receivedID: "local-1", ids: { [$0.id, $0.sharedID] }) == 0
    )
}

@Test func decidesActionFromPlayAndEpisodeFound() {
    #expect(EpisodeDeepLink.action(shouldPlay: true, episodeFound: true) == .playEpisode)
    #expect(EpisodeDeepLink.action(shouldPlay: true, episodeFound: false) == .openSeries)
    #expect(EpisodeDeepLink.action(shouldPlay: false, episodeFound: true) == .openSeries)
    #expect(EpisodeDeepLink.action(shouldPlay: false, episodeFound: false) == .openSeries)
}
