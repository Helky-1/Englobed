import Foundation
import Testing
@testable import StremioKit

@Test func tmdbExtractsImdbOnly() {
    #expect(LiveTMDBService.imdbID(from: "tt0137523") == "tt0137523")
    #expect(LiveTMDBService.imdbID(from: "tt0137523:1:2") == "tt0137523")
    #expect(LiveTMDBService.imdbID(from: "kitsu:123") == nil)
    #expect(LiveTMDBService.imdbID(from: "mal:456") == nil)
    #expect(LiveTMDBService.imdbID(from: "tmdb:550") == nil)
}

@Test func tmdbImageURL() {
    let url = LiveTMDBService.imageURL("/abc.jpg", size: "w500")
    #expect(url?.absoluteString == "https://image.tmdb.org/t/p/w500/abc.jpg")
}
