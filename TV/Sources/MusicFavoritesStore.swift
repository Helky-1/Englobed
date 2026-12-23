import Foundation
import Observation
import YouTubeMusicKit

@Observable
@MainActor
final class MusicFavoritesStore {
    static let shared = MusicFavoritesStore()

    private let defaults: UserDefaults
    private let storageKey = "youtubeMusic.favorites.v1"
    private(set) var favorites = MusicFavorites()

    var songs: [MusicSong] { favorites.songs }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: storageKey),
              let favorites = try? JSONDecoder().decode(MusicFavorites.self, from: data) else {
            return
        }
        self.favorites = favorites
    }

    func isFavorite(_ song: MusicSong) -> Bool {
        favorites.contains(song)
    }

    func toggle(_ song: MusicSong) {
        favorites.toggle(song)
        guard let data = try? JSONEncoder().encode(favorites) else { return }
        defaults.set(data, forKey: storageKey)
    }

    func removeAll() {
        favorites = MusicFavorites()
        defaults.removeObject(forKey: storageKey)
    }
}
